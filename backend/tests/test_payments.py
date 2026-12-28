from urllib.parse import urlencode
import pytest
from werkzeug.security import generate_password_hash
from app import paynow
from app.ext import db
from app.models import User, Order
from app.payments import Payment
from .test_core import client, auth, PW

KEY = "test-key"

def message(**values):
    pairs = list(values.items())
    return urlencode(pairs + [("hash", paynow.sign(pairs, KEY))])

@pytest.fixture
def order(client, monkeypatch):
    client.application.config.update(PAYNOW_INTEGRATION_ID="1", PAYNOW_INTEGRATION_KEY=KEY)
    monkeypatch.setattr(paynow, "post", lambda url, data=None: message(status="Ok", pollurl="https://fake/poll"))
    pt = auth(client, "patient")
    o = client.post("/api/v1/orders", headers=pt, json={"items": [{"medicine_id": 1, "qty": 2}]}).json["id"]
    return o, pt

def begin(client, o, h):
    return client.post(f"/api/v1/payments/order/{o}", headers=h, json={"phone": "0771111111"})

def callback(client, body):
    return client.post("/api/v1/payments/paynow/result", data=body,
                       content_type="application/x-www-form-urlencoded")

def test_callback_checks_hash_and_amount(client, order):
    o, pt = order
    assert begin(client, o, pt).status_code == 201
    ref = db.session.scalar(db.select(Payment)).reference
    good = message(reference=ref, amount="5.00", status="Paid")
    assert callback(client, good.replace("5.00", "0.01")).status_code == 401  # tampered
    assert callback(client, message(reference=ref, amount="0.01", status="Paid")).status_code == 400
    assert not db.session.get(Order, o).payment_ref
    assert callback(client, good).status_code == 200
    assert callback(client, good).status_code == 200  # repeat is harmless
    assert db.session.get(Order, o).payment_ref == ref
    assert begin(client, o, pt).status_code == 409

def test_other_patient_cannot_pay(client, order):
    o, _ = order
    db.session.add(User(email="other@t.com", password_hash=generate_password_hash(PW),
                        role="patient", is_verified=True))
    db.session.commit()
    assert begin(client, o, auth(client, "other")).status_code == 404
