import os, uuid
from datetime import timezone
from flask import Blueprint, request, g, abort
from marshmallow import Schema, fields, validate
from .auth import roles
from .ext import db, limiter
from .models import Base, C, M, fk, now
from .services import record, audit

bp = Blueprint("clinic", __name__)

class DoctorProfile(Base):
    __tablename__ = "profiles_doctor"
    user_id = fk("users.id", unique=True, nullable=False)
    name = C(db.String(80), nullable=False)
    specialty = C(db.String(80), nullable=False)

class Appointment(Base):
    __tablename__ = "consultations"
    doctor_id = fk("users.id", nullable=False)
    patient_id = fk("users.id")
    starts_at = C(db.DateTime(timezone=True), nullable=False)
    fee = C(M, nullable=False)
    status = C(db.String(12), default="open", nullable=False)  # open, booked, completed
    payment_ref = C(db.String(80), unique=True)
    notes = C(db.Text)

class Message(Base):
    __tablename__ = "messages"
    patient_id = fk("users.id", nullable=False)
    doctor_id = fk("users.id", nullable=False)
    sender_id = fk("users.id", nullable=False)
    text = C(db.String(1000), nullable=False)

class Profile(Schema):
    name = fields.Str(required=True, validate=validate.Length(2, 80))
    specialty = fields.Str(required=True, validate=validate.Length(2, 80))
class Slot(Schema):
    starts_at = fields.AwareDateTime(required=True)
    fee = fields.Decimal(required=True, places=2, validate=validate.Range(1, 1000))
class Notes(Schema):
    notes = fields.Str(required=True, validate=validate.Length(1, 4000))
class Text(Schema):
    text = fields.Str(required=True, validate=validate.Length(1, 1000))

body = lambda s: s.load(request.get_json(silent=True) or {})
iso = lambda t: (t if t.tzinfo else t.replace(tzinfo=timezone.utc)).isoformat()
profile = lambda uid: db.session.scalar(db.select(DoctorProfile).where(DoctorProfile.user_id == uid))

def doctor_name(uid):
    p = profile(uid)
    return f"Dr. {p.name}" if p else f"Doctor #{uid}"

def view(a, role):
    p = profile(a.doctor_id)
    return {"id": a.id, "starts_at": iso(a.starts_at), "fee": str(a.fee), "status": a.status,
            "paid": bool(a.payment_ref), "notes": a.notes, "specialty": p.specialty if p else "",
            "with": doctor_name(a.doctor_id) if role == "patient" else
                    (f"Patient #{a.patient_id}" if a.patient_id else "Open slot")}

def locked(i):
    return db.session.get(Appointment, i, with_for_update=True) or abort(404)

@bp.post("/doctor/profile")
@roles("doctor")
def save_profile():
    d = body(Profile())
    p = profile(g.user.id) or DoctorProfile(user_id=g.user.id)
    p.name, p.specialty = d["name"], d["specialty"]
    db.session.add(p); db.session.commit()
    return {"ok": True}

@bp.post("/doctor/slots")
@roles("doctor")
def add_slot():
    d = body(Slot())
    start = d["starts_at"].astimezone(timezone.utc)
    if start <= now(): return {"error": "choose a future time"}, 422
    db.session.add(Appointment(doctor_id=g.user.id, starts_at=start, fee=d["fee"])); db.session.commit()
    return {"ok": True}, 201

@bp.get("/doctors/slots")
@roles("patient")
def open_slots():
    q = db.select(Appointment).where(Appointment.status == "open", Appointment.starts_at > now()).order_by(Appointment.starts_at)
    return [view(a, "patient") for a in db.session.scalars(q)]

@bp.get("/appointments")
@roles("patient", "doctor")
def mine():
    col = Appointment.patient_id if g.user.role == "patient" else Appointment.doctor_id
    q = db.select(Appointment).where(col == g.user.id).order_by(Appointment.starts_at)
    return [view(a, g.user.role) for a in db.session.scalars(q)]

@bp.post("/appointments/<int:i>/book")
@roles("patient")
def book(i):
    a = locked(i)
    if a.status != "open": return {"error": "slot already taken"}, 409
    a.patient_id, a.status = g.user.id, "booked"
    audit("appointment_booked", g.user.id, i); db.session.commit()
    return {"ok": True}

@bp.post("/appointments/<int:i>/pay")
@roles("patient")
def pay(i):  # MOCK payment for development only
    a = locked(i)
    if os.getenv("ALLOW_DEV_PAY") != "1" or a.patient_id != g.user.id: abort(404)
    a.payment_ref = a.payment_ref or f"DEV-{uuid.uuid4().hex}"; db.session.commit()
    return {"ok": True}

@bp.post("/appointments/<int:i>/complete")
@roles("doctor")
def complete(i):
    a = locked(i)
    if a.doctor_id != g.user.id: abort(404)
    if a.status != "booked" or not a.payment_ref: return {"error": "not booked and paid"}, 409
    a.notes, a.status = body(Notes())["notes"], "completed"
    record("consultation", a.id, a.doctor_id, a.fee)
    audit("appointment_completed", g.user.id, i); db.session.commit()
    return {"ok": True}

def pair(other):  # chat only between a patient and doctor who share an appointment
    p, d = (g.user.id, other) if g.user.role == "patient" else (other, g.user.id)
    if not db.session.scalar(db.select(Appointment.id).where(Appointment.patient_id == p, Appointment.doctor_id == d).limit(1)):
        abort(403)
    return p, d

@bp.get("/chats")
@roles("patient", "doctor")
def chats():
    patient = g.user.role == "patient"
    col, other = (Appointment.patient_id, Appointment.doctor_id) if patient else (Appointment.doctor_id, Appointment.patient_id)
    ids = db.session.scalars(db.select(other).where(col == g.user.id, other.is_not(None)).distinct())

    def latest(i):
        p, d = (g.user.id, i) if patient else (i, g.user.id)
        m = db.session.scalar(
            db.select(Message)
            .where(Message.patient_id == p, Message.doctor_id == d)
            .order_by(Message.id.desc())
            .limit(1)
        )
        return {
            "last": m and m.text,
            "at": m and iso(m.created_at),
            "reply_due": bool(m and m.sender_id != g.user.id),
        }

    return [
        {
            "id": i,
            "name": doctor_name(i) if patient else f"Patient #{i}",
            **latest(i),
        }
        for i in ids
    ]

@bp.get("/chats/<int:other>")
@roles("patient", "doctor")
def read_chat(other):
    p, d = pair(other)
    q = db.select(Message).where(Message.patient_id == p, Message.doctor_id == d).order_by(Message.id.desc()).limit(100)
    return [{"id": m.id, "mine": m.sender_id == g.user.id, "text": m.text} for m in db.session.scalars(q)]

@bp.post("/chats/<int:other>")
@roles("patient", "doctor")
@limiter.limit("30/minute")
def send(other):
    p, d = pair(other)
    db.session.add(Message(patient_id=p, doctor_id=d, sender_id=g.user.id, text=body(Text())["text"]))
    db.session.commit()
    return {"ok": True}, 201
