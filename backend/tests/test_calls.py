import jwt as pyjwt
from werkzeug.security import generate_password_hash
from app.clinic import Appointment
from app.ext import db
from app.models import User, now
from .test_core import client, auth, PW

SECRET = "s" * 32

def test_only_a_paid_booking_gets_a_token(client):
    client.application.config.update(LIVEKIT_URL="wss://fake", LIVEKIT_API_KEY="key",
                                     LIVEKIT_API_SECRET=SECRET)
    doc = User(email="doctor@t.com", password_hash=generate_password_hash(PW), role="doctor", is_verified=True)
    db.session.add(doc); db.session.commit()
    a = Appointment(doctor_id=doc.id, patient_id=2, starts_at=now(), fee=10, status="booked")
    db.session.add(a); db.session.commit()
    pt = auth(client, "patient")
    url = f"/api/v1/calls/{doc.id}"
    assert client.post(url, headers=pt, json={"video": True}).status_code == 403  # unpaid

    a.payment_ref = "p1"; db.session.commit()
    r = client.post(url, headers=pt, json={"video": True})
    assert r.status_code == 200
    claims = pyjwt.decode(r.json["token"], SECRET, algorithms=["HS256"])
    assert claims["video"]["room"] == f"consult-2-{doc.id}"
