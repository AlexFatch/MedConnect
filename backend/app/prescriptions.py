import os, uuid
from datetime import timedelta, timezone
from flask import Blueprint, request, g, abort, current_app, make_response, send_file
from marshmallow import Schema, fields, validate
from .auth import roles
from .clinic import Appointment
from .ext import db, limiter
from .models import Base, Medicine, C, fk, now
from .services import audit

bp = Blueprint("rx", __name__)
MAX_BYTES = 5 * 1024 * 1024

class RxOnly(Base):
    __tablename__ = "rx_only_medicines"
    medicine_id = fk("medicines.id", unique=True, nullable=False)

class Prescription(Base):
    __tablename__ = "prescriptions"
    consultation_id = fk("consultations.id")
    patient_id = fk("users.id", nullable=False)
    medicine_id = fk("medicines.id", nullable=False)
    qty_left = C(db.Integer, default=0, nullable=False)
    dosage = C(db.String(200))
    file_name = C(db.String(60))
    status = C(db.String(10), default="pending", nullable=False)  # pending, verified, rejected
    expires_at = C(db.DateTime(timezone=True))

qty = validate.Range(1, 500)
class Issue(Schema):
    medicine_id = fields.Int(required=True)
    qty = fields.Int(required=True, validate=qty)
    dosage = fields.Str(required=True, validate=validate.Length(3, 200))
class Review(Schema):
    approve = fields.Bool(required=True)
    qty = fields.Int(validate=qty)
    dosage = fields.Str(validate=validate.Length(3, 200))

body = lambda s: s.load(request.get_json(silent=True) or {})
is_rx = lambda mid: db.session.scalar(db.select(RxOnly).where(RxOnly.medicine_id == mid))
expiry = lambda: now() + timedelta(days=30)  # PLACEHOLDER validity: confirm with a pharmacist
aware = lambda t: t if t.tzinfo else t.replace(tzinfo=timezone.utc)

def check_rx(patient_id, items):
    """Call inside the order transaction. Uses up prescribed quantity or aborts."""
    need = {}
    for it in items:
        need[it["medicine_id"]] = need.get(it["medicine_id"], 0) + it["qty"]
    for mid, wanted in sorted(need.items()):
        if not is_rx(mid): continue
        q = db.select(Prescription).where(Prescription.patient_id == patient_id, Prescription.medicine_id == mid,
            Prescription.status == "verified", Prescription.qty_left > 0).order_by(Prescription.id).with_for_update()
        for p in db.session.scalars(q):
            if aware(p.expires_at) <= now(): continue
            used = min(wanted, p.qty_left)
            p.qty_left -= used
            wanted -= used
        if wanted:
            db.session.rollback()
            abort(make_response({"error": "A verified prescription covering this quantity is required"}, 409))

@bp.get("/rx/catalog")
@roles("patient", "doctor", "pharmacy")
def catalog():
    q = db.select(Medicine)
    if g.user.role == "pharmacy": q = q.where(Medicine.pharmacy_id == g.user.id)
    return [{"id": m.id, "name": m.name, "rx_only": bool(is_rx(m.id))} for m in db.session.scalars(q)]

@bp.post("/rx/catalog/<int:i>/toggle")
@roles("pharmacy")
def toggle(i):
    m = db.session.get(Medicine, i)
    if not m or m.pharmacy_id != g.user.id: abort(404)
    flag = is_rx(i)
    db.session.delete(flag) if flag else db.session.add(RxOnly(medicine_id=i))
    audit("rx_only_changed", g.user.id, i, rx_only=not flag); db.session.commit()
    return {"ok": True}

@bp.post("/appointments/<int:i>/prescriptions")
@roles("doctor")
def issue(i):
    a, d = db.session.get(Appointment, i), body(Issue())
    if not a or a.doctor_id != g.user.id: abort(404)
    if not a.patient_id or not a.payment_ref: return {"error": "appointment not booked and paid"}, 409
    if not db.session.get(Medicine, d["medicine_id"]): abort(404)
    p = Prescription(consultation_id=i, patient_id=a.patient_id, medicine_id=d["medicine_id"],
                     qty_left=d["qty"], dosage=d["dosage"])
    db.session.add(p); db.session.flush()
    audit("rx_issued", g.user.id, p.id); db.session.commit()
    return {"id": p.id}, 201

@bp.post("/prescriptions/upload")
@roles("patient")
@limiter.limit("5/minute")
def upload():
    f, mid = request.files.get("file"), request.form.get("medicine_id", type=int)
    data = f.read(MAX_BYTES + 1) if f else b""
    ext = "jpg" if data.startswith(b"\xff\xd8\xff") else "png" if data.startswith(b"\x89PNG") else None
    if not ext or len(data) > MAX_BYTES or not mid or not db.session.get(Medicine, mid):
        return {"error": "choose a medicine and a JPEG or PNG under 5 MB"}, 422
    folder = os.path.join(current_app.instance_path, "rx")
    os.makedirs(folder, exist_ok=True)
    name = f"{uuid.uuid4().hex}.{ext}"
    with open(os.path.join(folder, name), "wb") as out: out.write(data)
    p = Prescription(patient_id=g.user.id, medicine_id=mid, file_name=name)
    db.session.add(p); db.session.flush()
    audit("rx_uploaded", g.user.id, p.id); db.session.commit()
    return {"id": p.id}, 201

@bp.get("/prescriptions")
@roles("patient", "pharmacy")
def listing():
    q = db.select(Prescription, Medicine.name).join(Medicine, Medicine.id == Prescription.medicine_id)
    q = q.where(Prescription.patient_id == g.user.id if g.user.role == "patient" else Medicine.pharmacy_id == g.user.id)
    return [{"id": p.id, "medicine_id": p.medicine_id, "medicine": name, "patient_id": p.patient_id,
             "qty_left": p.qty_left, "dosage": p.dosage, "status": p.status, "photo": bool(p.file_name),
             "expired": bool(p.expires_at and aware(p.expires_at) <= now())}
            for p, name in db.session.execute(q.order_by(Prescription.id.desc()))]

def visible(i):
    p = db.session.get(Prescription, i, with_for_update=True)
    if not p: abort(404)
    owner = p.patient_id if g.user.role == "patient" else db.session.get(Medicine, p.medicine_id).pharmacy_id
    if owner != g.user.id: abort(404)
    return p

@bp.get("/prescriptions/<int:i>/photo")
@roles("patient", "pharmacy")
def photo(i):
    p = visible(i)
    if not p.file_name: abort(404)
    audit("rx_photo_viewed", g.user.id, i); db.session.commit()
    return send_file(os.path.join(current_app.instance_path, "rx", p.file_name))

@bp.post("/prescriptions/<int:i>/review")
@roles("pharmacy")
def review(i):
    p, d = visible(i), body(Review())
    if p.status != "pending": return {"error": "already reviewed"}, 409
    if d["approve"]:
        p.qty_left, p.dosage = d.get("qty", p.qty_left), d.get("dosage", p.dosage)
        if not p.qty_left or not p.dosage: return {"error": "enter quantity and dosage"}, 422
        p.status, p.expires_at = "verified", expiry()
    else:
        p.status = "rejected"
    audit(f"rx_{p.status}", g.user.id, i); db.session.commit()
    return {"status": p.status}
