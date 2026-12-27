from app.ext import db
from app.prescriptions import RxOnly, Prescription, expiry
from .test_core import client, auth

def test_rx_only_needs_prescription(client):
    db.session.add(RxOnly(medicine_id=1)); db.session.commit()
    pt = auth(client, "patient")
    buy = lambda n: client.post("/api/v1/orders", headers=pt, json={"items": [{"medicine_id": 1, "qty": n}]}).status_code
    assert buy(1) == 409
    db.session.add(Prescription(patient_id=2, medicine_id=1, qty_left=2, status="verified", expires_at=expiry()))
    db.session.commit()
    assert buy(3) == 409
    assert buy(2) == 201
    assert buy(1) == 409  # used up
