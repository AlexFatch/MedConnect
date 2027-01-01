from datetime import timedelta, timezone
from flask import Blueprint, request, g, abort
from marshmallow import Schema, fields, validate
from .account import PatientDetails
from .auth import roles
from .clinic import Appointment, DoctorProfile, iso
from .deliveries import Delivery, ACTIVE
from .ext import db, limiter
from .models import Base, Order, User, C, fk, now

bp = Blueprint("im", __name__)
EVERYONE = ("patient", "doctor", "pharmacy", "driver")

class DirectMessage(Base):
    __tablename__ = "direct_messages"
    low_id = fk("users.id", nullable=False, index=True)
    high_id = fk("users.id", nullable=False, index=True)
    sender_id = fk("users.id", nullable=False)
    text = C(db.String(1000), nullable=False)
    read_at = C(db.DateTime(timezone=True))

class Presence(Base):
    __tablename__ = "presence"
    user_id = fk("users.id", unique=True, nullable=False)
    seen_at = C(db.DateTime(timezone=True), nullable=False)

class Text(Schema):
    text = fields.Str(required=True, validate=validate.Length(1, 1000))

def contact_ids():
    """Who the caller may talk to. Driver chats end with the delivery."""
    me, role = g.user.id, g.user.role
    q = lambda stmt: set(db.session.scalars(stmt))
    runs = lambda col, *where: q(db.select(col).join(Order, Order.id == Delivery.order_id)
                                 .where(Delivery.status.in_(ACTIVE), *where))
    if role == "doctor":
        ids = q(db.select(Appointment.patient_id).where(Appointment.doctor_id == me))
    elif role == "patient":
        ids = (q(db.select(Appointment.doctor_id).where(Appointment.patient_id == me))
               | q(db.select(Order.pharmacy_id).where(Order.patient_id == me))
               | runs(Delivery.driver_id, Order.patient_id == me))
    elif role == "pharmacy":
        ids = (q(db.select(Order.patient_id).where(Order.pharmacy_id == me))
               | runs(Delivery.driver_id, Order.pharmacy_id == me))
    else:
        ids = (runs(Order.patient_id, Delivery.driver_id == me)
               | runs(Order.pharmacy_id, Delivery.driver_id == me))
    return ids - {None}

def name_of(u):
    model = {"doctor": DoctorProfile, "patient": PatientDetails}.get(u.role)
    p = model and db.session.scalar(db.select(model).where(model.user_id == u.id))
    if p: return f"Dr. {p.name}" if u.role == "doctor" else p.name
    return f"{u.role.title()} #{u.id}"

def online(uid):
    t = db.session.scalar(db.select(Presence.seen_at).where(Presence.user_id == uid))
    if not t: return False
    return now() - (t if t.tzinfo else t.replace(tzinfo=timezone.utc)) < timedelta(seconds=70)

def thread(other):
    low, high = sorted((g.user.id, other))
    return db.select(DirectMessage).where(DirectMessage.low_id == low, DirectMessage.high_id == high)

def view(m):
    return {"id": m.id, "text": m.text, "mine": m.sender_id == g.user.id,
            "at": iso(m.created_at), "read": bool(m.read_at)}

def allowed(other):
    if other not in contact_ids(): abort(403)

@bp.post("/im/ping")
@roles(*EVERYONE)
def ping():
    p = db.session.scalar(db.select(Presence).where(Presence.user_id == g.user.id)) or Presence(user_id=g.user.id)
    p.seen_at = now(); db.session.add(p); db.session.commit()
    return {"ok": True}

@bp.get("/im/contacts")
@roles(*EVERYONE)
def contacts():
    out = []
    for i in contact_ids():
        u = db.session.get(User, i)
        last = db.session.scalar(thread(i).order_by(DirectMessage.id.desc()).limit(1))
        unread = db.session.scalar(thread(i).where(DirectMessage.sender_id == i, DirectMessage.read_at.is_(None))
                                   .with_only_columns(db.func.count(DirectMessage.id)))
        out.append({"id": i, "name": name_of(u), "role": u.role, "online": online(i),
                    "last": last and view(last), "unread": unread})
    return sorted(out, key=lambda c: c["last"]["id"] if c["last"] else 0, reverse=True)

@bp.get("/im/<int:other>")
@roles(*EVERYONE)
def read(other):
    allowed(other)
    found = db.session.scalars(thread(other).order_by(DirectMessage.id.desc()).limit(100)).all()
    for m in found:
        if m.sender_id == other and not m.read_at: m.read_at = now()
    db.session.commit()
    return {"online": online(other), "messages": [view(m) for m in found]}

@bp.post("/im/<int:other>")
@roles(*EVERYONE)
@limiter.limit("30/minute")
def send(other):
    allowed(other)
    text = Text().load(request.get_json(silent=True) or {})["text"]
    low, high = sorted((g.user.id, other))
    db.session.add(DirectMessage(low_id=low, high_id=high, sender_id=g.user.id, text=text))
    db.session.commit()
    return {"ok": True}, 201
