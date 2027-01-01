from werkzeug.security import generate_password_hash
from app.clinic import Appointment
from app.ext import db
from app.models import User, now
from .test_core import client, auth, PW

def test_chat_access_and_read_receipts(client):
    doc = User(email="doctor@t.com", password_hash=generate_password_hash(PW), role="doctor", is_verified=True)
    db.session.add(doc); db.session.commit()
    pt, dr = auth(client, "patient"), auth(client, "doctor")
    url = f"/api/v1/im/{doc.id}"
    assert client.post(url, headers=pt, json={"text": "hi"}).status_code == 403  # no appointment yet

    db.session.add(Appointment(doctor_id=doc.id, patient_id=2, starts_at=now(), fee=10, status="booked"))
    db.session.commit()
    assert client.post(url, headers=pt, json={"text": "hi"}).status_code == 201
    assert client.get(url, headers=pt).json["messages"][0]["read"] is False
    assert client.get("/api/v1/im/contacts", headers=dr).json[0]["unread"] == 1
    client.get("/api/v1/im/2", headers=dr)  # opening the chat marks it read
    assert client.get(url, headers=pt).json["messages"][0]["read"] is True
