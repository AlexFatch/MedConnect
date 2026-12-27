import os, uuid
from flask import Blueprint, g, abort
from .auth import roles
from .deliveries import Delivery, otp
from .ext import db
from .models import Order, Medicine, Ledger, User

bp = Blueprint("reads", __name__)
s = lambda v: None if v is None else str(v)
rows = lambda q: db.session.scalars(q)

def view(d, secret=False):
    if not d: return None
    out = {"id": d.id, "status": d.status, "fee": s(d.fee), "paid": bool(d.payment_ref)}
    if secret: out["otp"] = otp(d)
    return out

@bp.get("/orders")
@roles("patient", "pharmacy")
def orders():
    patient = g.user.role == "patient"
    col = Order.patient_id if patient else Order.pharmacy_id
    return [{"id": o.id, "total": str(o.total), "status": o.status, "paid": bool(o.payment_ref),
             "delivery": view(db.session.scalar(db.select(Delivery).where(Delivery.order_id == o.id)), patient)}
            for o in rows(db.select(Order).where(col == g.user.id).order_by(Order.id.desc()))]

@bp.get("/my/medicines")
@roles("pharmacy")
def stock():
    return [{"id": m.id, "name": m.name, "price": str(m.price), "stock": m.stock}
            for m in rows(db.select(Medicine).where(Medicine.pharmacy_id == g.user.id))]

@bp.get("/driver/active")
@roles("driver")
def active():
    q = db.select(Delivery).where(Delivery.driver_id == g.user.id, Delivery.status.in_(("accepted", "picked_up")))
    return [view(d) for d in rows(q)]

@bp.get("/earnings")
@roles("pharmacy", "driver", "doctor")
def earnings():
    return [{"type": e.transaction_type, "ref": e.ref_id, "payout": str(e.provider_payout)}
            for e in rows(db.select(Ledger).where(Ledger.provider_id == g.user.id))]

@bp.get("/admin/users")
@roles("admin")
def users():
    return [{"id": u.id, "email": u.email, "role": u.role, "verified": u.is_verified, "active": u.is_active}
            for u in rows(db.select(User).order_by(User.is_verified, User.id))]

@bp.post("/dev/pay/<any(order,delivery):kind>/<int:i>")
@roles("patient")
def dev_pay(kind, i):  # MOCK payment for development only
    if os.getenv("ALLOW_DEV_PAY") != "1": abort(404)
    item = db.session.get(Order if kind == "order" else Delivery, i) or abort(404)
    order = item if kind == "order" else db.session.get(Order, item.order_id)
    if order.patient_id != g.user.id or (kind == "delivery" and item.fee is None): abort(404)
    item.payment_ref = item.payment_ref or f"DEV-{uuid.uuid4().hex}"
    db.session.commit()
    return {"ok": True}
