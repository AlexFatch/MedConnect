import hashlib, hmac, math
from decimal import Decimal, ROUND_HALF_UP
from flask import Blueprint, request, g, abort, current_app
from marshmallow import Schema, fields, validate
from .auth import roles
from .ext import db, limiter
from .models import Base, Order, C, M, fk
from .services import record, audit, SandboxPayments

bp = Blueprint("deliveries", __name__)
ACTIVE = ("accepted", "picked_up")

class Delivery(Base):
    __tablename__ = "deliveries"
    order_id = fk("orders.id", unique=True, nullable=False)
    driver_id = fk("users.id")
    dropoff_lat = C(db.Float, nullable=False)
    dropoff_lng = C(db.Float, nullable=False)
    pickup_lat, pickup_lng = C(db.Float), C(db.Float)
    driver_lat, driver_lng = C(db.Float), C(db.Float)
    fee = C(M)
    payment_ref = C(db.String(80), unique=True)
    status = C(db.String(20), default="requested", nullable=False)  # open, accepted, picked_up, delivered
    otp_attempts = C(db.Integer, default=0, nullable=False)

class DriverStatus(Base):
    __tablename__ = "driver_status"
    driver_id = fk("users.id", unique=True, nullable=False)
    online = C(db.Boolean, default=False, nullable=False)

class Decline(Base):
    __tablename__ = "delivery_declines"
    delivery_id = fk("deliveries.id", nullable=False)
    driver_id = fk("users.id", nullable=False)

class Point(Schema):
    lat = fields.Float(required=True, validate=validate.Range(-90, 90))
    lng = fields.Float(required=True, validate=validate.Range(-180, 180))
class Online(Schema):
    online = fields.Bool(required=True)
class Code(Schema):
    code = fields.Str(required=True, validate=validate.Regexp(r"^\d{6}$"))

body = lambda s: s.load(request.get_json(silent=True) or {})

def otp(d):  # derived from the server secret, so never stored
    mac = hmac.new(current_app.config["JWT_SECRET_KEY"].encode(), f"otp:{d.id}".encode(), hashlib.sha256)
    return f"{int(mac.hexdigest(), 16) % 10**6:06d}"

def fee_for(a, b, c, d):
    """PLACEHOLDER pricing: straight-line km (not road distance), $1.00 + $0.50/km."""
    a, b, c, d = map(math.radians, (a, b, c, d))
    h = math.sin((c-a)/2)**2 + math.cos(a)*math.cos(c)*math.sin((d-b)/2)**2
    km = 2 * 6371 * math.asin(math.sqrt(h))
    return (Decimal("1") + Decimal("0.5") * Decimal(str(km))).quantize(Decimal("0.01"), ROUND_HALF_UP)

def locked(i):
    return db.session.get(Delivery, i, with_for_update=True) or abort(404)

def mine(i):
    d = locked(i)
    if d.driver_id != g.user.id or d.status not in ACTIVE: abort(404)
    return d

def done(d, action):
    audit(f"delivery_{action}", g.user.id, d.id); db.session.commit()
    return {"id": d.id, "status": d.status}

@bp.post("/orders/<int:i>/delivery")
@roles("patient")
def request_delivery(i):
    o = db.session.get(Order, i, with_for_update=True)
    if not o or o.patient_id != g.user.id: abort(404)
    if db.session.scalar(db.select(Delivery).where(Delivery.order_id == i)):
        return {"error": "delivery already requested"}, 409
    p = body(Point())
    d = Delivery(order_id=i, dropoff_lat=p["lat"], dropoff_lng=p["lng"])
    db.session.add(d); db.session.flush()
    return done(d, "requested"), 201

@bp.get("/orders/<int:i>/delivery")
@roles("patient")
def track(i):
    o = db.session.get(Order, i)
    d = db.session.scalar(db.select(Delivery).where(Delivery.order_id == i))
    if not o or o.patient_id != g.user.id or not d: abort(404)
    return {"id": d.id, "status": d.status, "fee": d.fee and str(d.fee), "paid": bool(d.payment_ref),
            "driver": {"lat": d.driver_lat, "lng": d.driver_lng}, "otp": otp(d)}

@bp.post("/deliveries/<int:i>/dispatch")
@roles("pharmacy")
def dispatch(i):
    d = locked(i)
    if db.session.get(Order, d.order_id).pharmacy_id != g.user.id: abort(404)
    if d.status != "requested": return {"error": "already dispatched"}, 409
    p = body(Point())
    d.pickup_lat, d.pickup_lng, d.status = p["lat"], p["lng"], "open"
    d.fee = fee_for(p["lat"], p["lng"], d.dropoff_lat, d.dropoff_lng)
    return done(d, "dispatched")

@bp.post("/payments/webhook/delivery")
def paid():  # MOCK sandbox payload: {delivery_id, ref, amount}
    pay = SandboxPayments(current_app.config["WEBHOOK_SECRET"])
    if not pay.verify(request.get_data(), request.headers.get("X-Signature")): abort(401)
    p = request.get_json()
    d = locked(p["delivery_id"])
    if str(d.fee) != p["amount"]: abort(400)
    if not d.payment_ref:
        d.payment_ref = p["ref"]; audit("delivery_paid", target=d.id); db.session.commit()
    return {"ok": True}

def status_of(uid):
    q = db.select(DriverStatus).where(DriverStatus.driver_id == uid).with_for_update()
    return db.session.scalar(q)

@bp.post("/driver/online")
@roles("driver")
def set_online():
    s = status_of(g.user.id) or DriverStatus(driver_id=g.user.id)
    s.online = body(Online())["online"]
    db.session.add(s); db.session.commit()
    return {"online": s.online}

@bp.get("/driver/jobs")
@roles("driver")
def jobs():
    s = status_of(g.user.id)
    if not s or not s.online: return []
    declined = db.select(Decline.delivery_id).where(Decline.driver_id == g.user.id)
    q = db.select(Delivery).where(Delivery.status == "open", Delivery.payment_ref.is_not(None),
                                  Delivery.id.not_in(declined))
    return [{"id": d.id, "fee": str(d.fee), "pickup": [d.pickup_lat, d.pickup_lng],
             "dropoff": [d.dropoff_lat, d.dropoff_lng]} for d in db.session.scalars(q)]

@bp.post("/deliveries/<int:i>/<any(accept,reject):action>")
@roles("driver")
def respond(i, action):
    s = status_of(g.user.id)  # row lock stops one driver accepting two jobs at once
    d = locked(i)
    if not s or not s.online or d.status != "open" or not d.payment_ref:
        return {"error": "job not available"}, 409
    if action == "reject":
        db.session.add(Decline(delivery_id=i, driver_id=g.user.id))
        return done(d, "rejected")
    if db.session.scalar(db.select(Delivery.id).where(Delivery.driver_id == g.user.id, Delivery.status.in_(ACTIVE))):
        return {"error": "finish your active delivery first"}, 409
    d.driver_id, d.status = g.user.id, "accepted"
    return done(d, "accepted")

@bp.post("/deliveries/<int:i>/ping")
@roles("driver")
def ping(i):
    d, p = mine(i), body(Point())
    d.driver_lat, d.driver_lng = p["lat"], p["lng"]
    db.session.commit()
    return {"ok": True}

@bp.post("/deliveries/<int:i>/pickup")
@roles("driver")
def pickup(i):
    d = mine(i)
    ready = db.session.get(Order, d.order_id).status in ("ready_for_pickup", "completed")
    if d.status != "accepted" or not ready: return {"error": "order not ready"}, 409
    d.status = "picked_up"
    return done(d, "picked_up")

@bp.post("/deliveries/<int:i>/confirm")
@roles("driver")
@limiter.limit("10/minute")
def confirm(i):
    d, code = mine(i), body(Code())["code"]
    if d.status != "picked_up": return {"error": "not picked up"}, 409
    if d.otp_attempts >= 5: return {"error": "locked, contact admin"}, 423
    if not hmac.compare_digest(code, otp(d)):
        d.otp_attempts += 1
        audit("otp_failed", g.user.id, d.id); db.session.commit()
        return {"error": "wrong code"}, 400
    d.status = "delivered"
    record("delivery", d.id, g.user.id, d.fee)
    return done(d, "delivered")

@bp.post("/admin/deliveries/<int:i>/unlock")
@roles("admin")
def unlock(i):
    d = locked(i); d.otp_attempts = 0
    return done(d, "unlocked")
