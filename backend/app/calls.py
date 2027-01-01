from datetime import timedelta, timezone
import jwt as pyjwt
from flask import Blueprint, request, g, abort, current_app
from .auth import roles
from .chat import DirectMessage, thread
from .clinic import Appointment
from .ext import db, limiter
from .models import now
from .services import audit

bp = Blueprint("calls", __name__)

@bp.post("/calls/<int:other>")
@roles("patient", "doctor")
@limiter.limit("10/minute")
def token(other):
    cfg = current_app.config
    url, key, secret = (cfg.get(k) for k in ("LIVEKIT_URL", "LIVEKIT_API_KEY", "LIVEKIT_API_SECRET"))
    if not (url and key and secret): return {"error": "calls are not configured"}, 503
    patient, doctor = (g.user.id, other) if g.user.role == "patient" else (other, g.user.id)
    paid = db.session.scalar(db.select(Appointment.id).where(
        Appointment.patient_id == patient, Appointment.doctor_id == doctor,
        Appointment.payment_ref.is_not(None)).limit(1))
    if not paid: abort(403)

    video = bool((request.get_json(silent=True) or {}).get("video"))
    note = f"📞 {'Video' if video else 'Voice'} call started. Tap the call button to join."
    last = db.session.scalar(thread(other).order_by(DirectMessage.id.desc()).limit(1))
    recent = last and last.text == note and now() - (
        last.created_at if last.created_at.tzinfo else last.created_at.replace(tzinfo=timezone.utc)
    ) < timedelta(minutes=5)
    if not recent:
        low, high = sorted((g.user.id, other))
        db.session.add(DirectMessage(low_id=low, high_id=high, sender_id=g.user.id, text=note))
        audit("call_started", g.user.id, other, video=video)
        db.session.commit()

    start = now()
    claims = {"iss": key, "sub": str(g.user.id), "nbf": start, "exp": start + timedelta(minutes=10),
              "video": {"roomJoin": True, "room": f"consult-{patient}-{doctor}"}}
    return {"url": url, "token": pyjwt.encode(claims, secret, algorithm="HS256")}
