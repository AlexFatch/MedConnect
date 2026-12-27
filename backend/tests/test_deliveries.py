import json
from app.ext import db
from app.models import User, CommissionRule
from app.services import SandboxPayments
from .test_core import client, auth, SECRET, PW
from werkzeug.security import generate_password_hash

def test_delivery_flow(client):
    db.session.add(User(email="driver@t.com", password_hash=generate_password_hash(PW), role="driver", is_verified=True))
    db.session.add(CommissionRule(transaction_type="delivery", percentage=15))
    db.session.commit()
    pt, ph, dr = (auth(client, r) for r in ("patient", "pharmacy", "driver"))

    def post(url, h, body=None):
        return client.post("/api/v1" + url, headers=h, json=body or {})

    o = post("/orders", pt, {"items": [{"medicine_id": 1, "qty": 1}]}).json["id"]
    here = {"lat": -17.83, "lng": 31.05}
    d = post(f"/orders/{o}/delivery", pt, here).json["id"]
    post(f"/deliveries/{d}/dispatch", ph, here)  # same point, so fee is 1.00
    raw = json.dumps({"delivery_id": d, "ref": "d1", "amount": "1.00"}).encode()
    client.post("/api/v1/payments/webhook/delivery", data=raw, content_type="application/json",
                headers={"X-Signature": SandboxPayments(SECRET).sign(raw)})
    post("/driver/online", dr, {"online": True})
    assert post(f"/deliveries/{d}/accept", dr).status_code == 200
    post(f"/orders/{o}/advance", ph); post(f"/orders/{o}/advance", ph)
    assert post(f"/deliveries/{d}/pickup", dr).status_code == 200
    code = client.get(f"/api/v1/orders/{o}/delivery", headers=pt).json["otp"]
    wrong = "000000" if code != "000000" else "111111"
    assert post(f"/deliveries/{d}/confirm", dr, {"code": wrong}).status_code == 400
    assert post(f"/deliveries/{d}/confirm", dr, {"code": code}).json["status"] == "delivered"
    e = client.get("/api/v1/admin/ledger", headers=auth(client, "admin")).json[0]
    assert (e["type"], e["commission"], e["payout"]) == ("delivery", "0.15", "0.85")
