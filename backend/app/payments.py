import uuid
from datetime import timedelta, timezone
from decimal import Decimal, InvalidOperation
from urllib.parse import parse_qsl
from flask import Blueprint, request, g, abort, current_app
from marshmallow import Schema, fields, validate
from . import paynow
from .auth import roles
from .clinic import Appointment
from .deliveries import Delivery
from .ext import db, limiter
from .models import Base, Order, C, M, fk, now
from .services import audit

bp = Blueprint("payments", __name__)
PAID = ("paid", "awaiting delivery", "delivered")
FINAL = PAID + ("cancelled", "failed", "refunded", "disputed")
MODELS = {"order": Order, "delivery": Delivery, "consultation": Appointment}

class Payment(Base):
    __tablename__ = "payments"
    kind = C(db.String(12), nullable=False)
    ref_id = C(db.Integer, nullable=False)
    patient_id = fk("users.id", nullable=False)
    amount = C(M, nullable=False)
    reference = C(db.String(40), unique=True, nullable=False)
    poll_url = C(db.String(300))
    status = C(db.String(30), default="created", nullable=False)

class Start(Schema):
    phone = fields.Str(required=True, validate=validate.Regexp(r"^07\d{8}$"))

def target(kind, i):
    """Lock the thing being paid for; return it with its owner and server-side amount."""
    item = db.session.get(MODELS[kind], i, with_for_update=True) or abort(404)
    if kind == "order":
        return item, item.patient_id, item.total
    if kind == "delivery":
        return item, db.session.get(Order, item.order_id).patient_id, item.fee
    return item, item.patient_id, item.fee

def apply(payment_id, data):
    """Only ever call this with data that passed the hash check."""
    p = db.session.get(Payment, payment_id, with_for_update=True, populate_existing=True)
    try:
        amount = Decimal(data.get("amount", ""))
    except InvalidOperation:
        amount = None
    if data.get("reference") != p.reference or amount != p.amount:
        audit("paynow_mismatch", target=p.id); db.session.commit()
        return False
    p.status = data.get("status", "").lower()[:30]
    if p.status in PAID:
        item = target(p.kind, p.ref_id)[0]
        if not item.payment_ref:
            item.payment_ref = p.reference
            audit("paynow_paid", target=p.id)
        elif item.payment_ref != p.reference:
            audit("paynow_duplicate", target=p.id)  # needs a manual refund
    db.session.commit()
    return True

def view(p):
    return {"id": p.id, "status": p.status, "paid": p.status in PAID}

@bp.post("/payments/<any(order,delivery,consultation):kind>/<int:i>")
@roles("patient")
@limiter.limit("5/minute")
def begin(kind, i):
    cfg = current_app.config
    if not cfg.get("PAYNOW_INTEGRATION_ID") or not cfg.get("PAYNOW_INTEGRATION_KEY"):
        return {"error": "Paynow is not configured"}, 503
    phone = Start().load(request.get_json(silent=True) or {})["phone"]
    item, owner, amount = target(kind, i)
    if owner != g.user.id: abort(404)
    if item.payment_ref: return {"error": "already paid"}, 409
    if amount is None or (kind == "consultation" and item.status != "booked"):
        return {"error": "not ready for payment"}, 409
    last = db.session.scalar(db.select(Payment).where(Payment.kind == kind, Payment.ref_id == i)
                             .order_by(Payment.id.desc()).limit(1))
    if last and last.status not in FINAL:
        created = last.created_at if last.created_at.tzinfo else last.created_at.replace(tzinfo=timezone.utc)
        if now() - created < timedelta(minutes=2):
            return view(last)  # don't send a second prompt
    p = Payment(kind=kind, ref_id=i, patient_id=owner, amount=amount,
                reference=f"MC-{uuid.uuid4().hex[:20]}")
    db.session.add(p); db.session.commit()  # saved and unlocked before the network call
    try:
        data = paynow.start(cfg, p.reference, p.amount, phone,
                            cfg.get("PAYNOW_AUTH_EMAIL") or g.user.email)
    except paynow.PaynowError as e:
        p.status = "failed"; db.session.commit()
        return {"error": f"payment not started: {e}"}, 502
    p.poll_url, p.status = data.get("pollurl"), "sent"
    db.session.commit()
    return {**view(p), "instructions": data.get("instructions")}, 201

@bp.get("/payments/<int:i>")
@roles("patient")
def status(i):
    p = db.session.get(Payment, i)
    if not p or p.patient_id != g.user.id: abort(404)
    if p.poll_url and p.status not in FINAL:
        try:
            apply(p.id, paynow.poll(current_app.config, p.poll_url))
        except paynow.PaynowError:
            pass  # keep the last known status; the app polls again
    return view(p)

@bp.post("/payments/paynow/result")
def result():
    body = request.get_data(as_text=True)
    try:
        data = paynow.parse(body, current_app.config["PAYNOW_INTEGRATION_KEY"])
    except (paynow.PaynowError, KeyError):
        abort(401)
    p = db.session.scalar(db.select(Payment).where(Payment.reference == dict(parse_qsl(body)).get("reference"))) or abort(404)
    if not apply(p.id, data): abort(400)
    return {"ok": True}
