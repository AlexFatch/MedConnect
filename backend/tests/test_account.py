from werkzeug.security import generate_password_hash
from app.ext import db
from app.models import User
from .test_core import client, auth, PW

def test_name_and_places(client):
    pt = auth(client, "patient")
    assert client.put("/api/v1/me", headers=pt, json={"name": "Test Patient"}).status_code == 200
    assert client.get("/api/v1/me", headers=pt).json["name"] == "Test Patient"
    place = {"label": "Home", "address": "12 Example Road", "lat": -17.83, "lng": 31.05}
    assert client.post("/api/v1/me/places", headers=pt, json={**place, "lat": 200}).status_code == 422
    i = client.post("/api/v1/me/places", headers=pt, json=place).json["id"]

    db.session.add(User(email="other@t.com", password_hash=generate_password_hash(PW),
                        role="patient", is_verified=True))
    db.session.commit()
    other = auth(client, "other")
    assert client.get("/api/v1/me/places", headers=other).json == []
    assert client.delete(f"/api/v1/me/places/{i}", headers=other).status_code == 404
    assert client.delete(f"/api/v1/me/places/{i}", headers=pt).status_code == 200
