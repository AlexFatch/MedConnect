from flask import Blueprint, request, g, abort, current_app
from marshmallow import Schema, fields, validate
from .auth import roles
from .ext import db
from .models import Medicine, Order, CommissionRule, Ledger, TYPES
from .services import record, audit, SandboxPayments
from .prescriptions import check_rx

bp = Blueprint("api", __name__)
positive = validate.Range(min=1)

class Med(Schema):
    name = fields.Str(required=True, validate=validate.Length(1, 120))
    price = fields.Decimal(required=True, places=2, validate=validate.Range(min=0.01, max=100000))
    stock = fields.Int(required=True, validate=validate.Range(min=0))
class Item(Schema):
    medicine_id = fields.Int(required=True)
    qty = fields.Int(required=True, validate=positive)
class NewOrder(Schema):
    items = fields.List(fields.Nested(Item), required=True, validate=validate.Length(1, 50))
class Rule(Schema):
    transaction_type = fields.Str(required=True, validate=validate.OneOf(TYPES))
    percentage = fields.Decimal(required=True, validate=validate.Range(0, 100))

body = lambda s: s.load(request.get_json(silent=True) or {})

@bp.get("/medicines")
@roles("patient", "pharmacy", "admin")
def medicines():
    return [{"id": m.id, "name": m.name, "price": str(m.price), "stock": m.stock}
            for m in db.session.scalars(db.select(Medicine))]

@bp.post("/medicines")
@roles("pharmacy")
def add_medicine():
    m = Medicine(pharmacy_id=g.user.id, **body(Med()))
    db.session.add(m); db.session.commit()
    return {"id": m.id}, 201

@bp.post("/orders")
@roles("patient")
def place_order():
    items, total, pharmacy = body(NewOrder())["items"], 0, None
    check_rx(g.user.id, items)
    for it in sorted(items, key=lambda x: x["medicine_id"]):  # stable lock order
        m = db.session.get(Medicine, it["medicine_id"], with_for_update=True)
        if not m or m.stock < it["qty"] or pharmacy not in (None, m.pharmacy_id):
            db.session.rollback()
            return {"error": "unavailable item or mixed pharmacies"}, 409
        pharmacy = m.pharmacy_id
        m.stock -= it["qty"]
        total += m.price * it["qty"]  # server prices only
    o = Order(patient_id=g.user.id, pharmacy_id=pharmacy, items=items, total=total)
    db.session.add(o); db.session.commit()
    return {"id": o.id, "total": str(o.total), "status": o.status}, 201

NEXT = {"pending": "packed", "packed": "ready_for_pickup", "ready_for_pickup": "completed"}

@bp.post("/orders/<int:i>/advance")
@roles("pharmacy")
def advance(i):
    o = db.session.get(Order, i, with_for_update=True)
    if not o or o.pharmacy_id != g.user.id: abort(404)
    target = NEXT.get(o.status)
    if not target or (target == "completed" and not o.payment_ref):
        return {"error": "already completed or unpaid"}, 409
    o.status = target
    if target == "completed":
        record("medicine", o.id, o.pharmacy_id, o.total)
    audit(f"order_{target}", g.user.id, o.id); db.session.commit()
    return {"status": target}

@bp.post("/payments/webhook")
def webhook():  # MOCK sandbox payload: {order_id, ref, amount}
    pay = SandboxPayments(current_app.config["WEBHOOK_SECRET"])
    if not pay.verify(request.get_data(), request.headers.get("X-Signature")): abort(401)
    d = request.get_json()
    o = db.session.get(Order, d["order_id"], with_for_update=True)
    if not o or str(o.total) != d["amount"]: abort(400)
    if not o.payment_ref:
        o.payment_ref = d["ref"]; audit("order_paid", target=o.id); db.session.commit()
    return {"ok": True}

@bp.post("/admin/commissions")
@roles("admin")
def set_rule():
    d = body(Rule())
    db.session.add(CommissionRule(**d)); audit("rule_set", g.user.id, type=d["transaction_type"], pct=str(d["percentage"]))
    db.session.commit()
    return {"ok": True}, 201

@bp.get("/admin/ledger")
@roles("admin")
def ledger():
    return [{"type": e.transaction_type, "ref": e.ref_id, "gross": str(e.gross_amount),
             "commission": str(e.platform_commission), "payout": str(e.provider_payout),
             "at": e.created_at.isoformat()} for e in db.session.scalars(db.select(Ledger))]
