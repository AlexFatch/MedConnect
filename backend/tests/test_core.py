import json
from datetime import timedelta
from decimal import Decimal
import pytest
from werkzeug.security import generate_password_hash
from app import create_app
from app.auth import digest
from app.ext import db
from app.models import *
from app.services import split, SandboxPayments

PW, SECRET = "password123", "w" * 32

@pytest.fixture
def client():
    app = create_app({"TESTING": True, "SQLALCHEMY_DATABASE_URI": "sqlite://",
                      "JWT_SECRET_KEY": "k" * 32, "WEBHOOK_SECRET": SECRET, "RATELIMIT_ENABLED": False})
    with app.app_context():
        db.create_all()
        for r in ("admin", "patient", "pharmacy"):
            db.session.add(User(email=f"{r}@t.com", password_hash=generate_password_hash(PW), role=r, is_verified=True))
        db.session.flush()
        for code, days in (("good", 1), ("old", -1)):
            db.session.add(RegToken(code_hash=digest(code), role="driver", issued_by=1, expires_at=now() + timedelta(days=days)))
        db.session.add(CommissionRule(transaction_type="medicine", percentage=10))
        db.session.add(Medicine(pharmacy_id=3, name="x", price=Decimal("2.50"), stock=5))
        db.session.commit()
        yield app.test_client()

def auth(c, role):
    r = c.post("/api/v1/auth/login", json={"email": f"{role}@t.com", "password": PW})
    return {"Authorization": "Bearer " + r.json["access_token"]}

def reg(c, token, email):
    return c.post("/api/v1/auth/register", json={"email": email, "password": PW, "token": token}).status_code

def test_tokens(client):
    assert reg(client, "old", "a@t.com") == 400
    assert reg(client, "nope", "a@t.com") == 400
    assert reg(client, "good", "a@t.com") == 201
    assert reg(client, "good", "b@t.com") == 400  # single use

def test_rbac(client):
    assert client.get("/api/v1/admin/ledger").status_code == 401
    assert client.get("/api/v1/admin/ledger", headers=auth(client, "patient")).status_code == 403
    h = auth(client, "patient")
    client.post("/api/v1/admin/users/2/suspend", headers=auth(client, "admin"))
    assert client.get("/api/v1/medicines", headers=h).status_code == 403

@pytest.mark.parametrize("gross,pct,fee,net", [("100", 8, "8.00", "92.00"), ("0.05", 10, "0.01", "0.04"), ("19.99", "12.5", "2.50", "17.49")])
def test_split(gross, pct, fee, net):
    assert split(gross, pct)[1:] == (Decimal(fee), Decimal(net))

def test_order_to_ledger(client):
    r = client.post("/api/v1/orders", headers=auth(client, "patient"), json={"items": [{"medicine_id": 1, "qty": 2}]})
    assert r.json["total"] == "5.00"
    ph, url = auth(client, "pharmacy"), f"/api/v1/orders/{r.json['id']}/advance"
    client.post(url, headers=ph); client.post(url, headers=ph)
    assert client.post(url, headers=ph).status_code == 409  # unpaid
    raw = json.dumps({"order_id": r.json["id"], "ref": "p1", "amount": "5.00"}).encode()
    assert client.post("/api/v1/payments/webhook", data=raw, content_type="application/json",
                       headers={"X-Signature": SandboxPayments(SECRET).sign(raw)}).status_code == 200
    assert client.post(url, headers=ph).status_code == 200
    e = client.get("/api/v1/admin/ledger", headers=auth(client, "admin")).json[0]
    assert (e["commission"], e["payout"]) == ("0.50", "4.50")
