from flask import Blueprint, request, g, abort
from marshmallow import Schema, fields, validate
from .auth import roles
from .ext import db
from .models import Base, C, fk

bp = Blueprint("account", __name__)
MAX_PLACES = 10

class PatientDetails(Base):
    __tablename__ = "patient_details"
    user_id = fk("users.id", unique=True, nullable=False)
    name = C(db.String(80), nullable=False)

class SavedPlace(Base):
    __tablename__ = "saved_places"
    user_id = fk("users.id", nullable=False, index=True)
    label = C(db.String(30), nullable=False)
    address = C(db.String(200), nullable=False)
    lat = C(db.Float, nullable=False)
    lng = C(db.Float, nullable=False)

class Name(Schema):
    name = fields.Str(required=True, validate=validate.Length(2, 80))
class Place(Schema):
    label = fields.Str(required=True, validate=validate.Length(1, 30))
    address = fields.Str(required=True, validate=validate.Length(3, 200))
    lat = fields.Float(required=True, validate=validate.Range(-90, 90))
    lng = fields.Float(required=True, validate=validate.Range(-180, 180))

body = lambda s: s.load(request.get_json(silent=True) or {})
details = lambda: db.session.scalar(db.select(PatientDetails).where(PatientDetails.user_id == g.user.id))
places = lambda: db.session.scalars(db.select(SavedPlace).where(SavedPlace.user_id == g.user.id)
                                    .order_by(SavedPlace.id)).all()

@bp.get("/me")
@roles("patient")
def me():
    d = details()
    return {"email": g.user.email, "name": d.name if d else None}

@bp.put("/me")
@roles("patient")
def rename():
    name = body(Name())["name"].strip()
    d = details() or PatientDetails(user_id=g.user.id)
    d.name = name
    db.session.add(d); db.session.commit()
    return {"name": name}

@bp.get("/me/places")
@roles("patient")
def list_places():
    return [{"id": p.id, "label": p.label, "address": p.address, "lat": p.lat, "lng": p.lng} for p in places()]

@bp.post("/me/places")
@roles("patient")
def add_place():
    d = body(Place())
    if len(places()) >= MAX_PLACES: return {"error": "delete a saved place first"}, 409
    p = SavedPlace(user_id=g.user.id, **d)
    db.session.add(p); db.session.commit()
    return {"id": p.id}, 201

@bp.delete("/me/places/<int:i>")
@roles("patient")
def delete_place(i):
    p = db.session.get(SavedPlace, i)
    if not p or p.user_id != g.user.id: abort(404)
    db.session.delete(p); db.session.commit()
    return {"ok": True}
