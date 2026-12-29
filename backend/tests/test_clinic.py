from datetime import timedelta

from werkzeug.security import generate_password_hash

from app.clinic import Appointment
from app.ext import db
from app.models import User, now
from .test_core import PW, auth, client


def test_chat_list_includes_latest_message_and_reply_status(client):
    doctor = User(
        email="doctor@t.com",
        password_hash=generate_password_hash(PW),
        role="doctor",
        is_verified=True,
    )
    db.session.add(doctor)
    db.session.flush()
    db.session.add(
        Appointment(
            doctor_id=doctor.id,
            patient_id=2,
            starts_at=now() + timedelta(days=1),
            fee="25.00",
            status="booked",
        )
    )
    db.session.commit()

    patient_chats = client.get("/api/v1/chats", headers=auth(client, "patient"))
    assert patient_chats.json == [
        {
            "id": doctor.id,
            "name": "Doctor #{}".format(doctor.id),
            "last": None,
            "at": None,
            "reply_due": False,
        }
    ]

    client.post(
        f"/api/v1/chats/{doctor.id}",
        headers=auth(client, "patient"),
        json={"text": "I need help with my prescription."},
    )

    doctor_chats = client.get("/api/v1/chats", headers=auth(client, "doctor"))
    preview = doctor_chats.json[0]
    assert preview["last"] == "I need help with my prescription."
    assert preview["at"] is not None
    assert preview["reply_due"] is True

    client.post(
        "/api/v1/chats/2",
        headers=auth(client, "doctor"),
        json={"text": "I can help with that."},
    )
    patient_preview = client.get(
        "/api/v1/chats", headers=auth(client, "patient")
    ).json[0]
    assert patient_preview["last"] == "I can help with that."
    assert patient_preview["reply_due"] is True
