import hashlib, secrets
from datetime import timedelta, timezone
from functools import wraps
from flask import Blueprint, request, g, abort
from flask_jwt_extended import create_access_token, create_refresh_token, get_jwt_identity, jwt_required, verify_jwt_in_request
from marshmallow import Schema, fields, validate
from werkzeug.security import generate_password_hash, check_password_hash
from .ext import db, limiter
from .models import User, RegToken, ROLES, now
from .services import audit

bp = Blueprint("auth", __name__)
digest = lambda s: hashlib.sha256(s.encode()).hexdigest()

def roles(*allowed):
    def deco(fn):
        @wraps(fn)
        def inner(*a, **kw):
            verify_jwt_in_request()
            u = db.session.get(User, int(get_jwt_identity()))  # fresh read: suspension is immediate
            if not u or not u.is_active or not u.is_verified or u.role not in allowed:
                abort(403)
            g.user = u
            return fn(*a, **kw)
        return inner
    return deco

class Login(Schema):
    email = fields.Email(required=True)
    password = fields.Str(required=True, validate=validate.Length(8, 128))
class Register(Login):
    token = fields.Str(required=True)
class NewToken(Schema):
    role = fields.Str(required=True, validate=validate.OneOf(ROLES[:-1]))
    max_uses = fields.Int(load_default=1, validate=validate.Range(1, 100))
    days = fields.Int(load_default=7, validate=validate.Range(1, 90))

@bp.post("/auth/register")
@limiter.limit("5/minute")
def register():
    d = Register().load(request.get_json(silent=True) or {})
    email = d["email"].lower()
    t = db.session.scalar(db.select(RegToken).where(RegToken.code_hash == digest(d["token"])).with_for_update())
    exp = t and (t.expires_at if t.expires_at.tzinfo else t.expires_at.replace(tzinfo=timezone.utc))
    if not t or t.revoked_at or exp <= now() or t.used_count >= t.max_uses:
        audit("register_rejected", target=t and t.id, email=email)
        db.session.commit()
        return {"error": "invalid or expired token"}, 400
    if db.session.scalar(db.select(User).where(User.email == email)):
        return {"error": "email already registered"}, 409
    u = User(email=email, password_hash=generate_password_hash(d["password"]),
             role=t.role, is_verified=t.role == "patient")  # role comes from the token only
    t.used_count += 1
    db.session.add(u); db.session.flush()
    audit("token_redeemed", u.id, t.id)
    db.session.commit()
    return {"id": u.id, "role": u.role, "is_verified": u.is_verified}, 201

@bp.post("/auth/login")
@limiter.limit("10/minute")
def login():
    d = Login().load(request.get_json(silent=True) or {})
    u = db.session.scalar(db.select(User).where(User.email == d["email"].lower()))
    if not u or not u.is_active or not check_password_hash(u.password_hash, d["password"]):
        return {"error": "bad credentials"}, 401
    return {"access_token": create_access_token(str(u.id)), "refresh_token": create_refresh_token(str(u.id)),
            "role": u.role, "is_verified": u.is_verified}

@bp.post("/auth/refresh")
@jwt_required(refresh=True)
def refresh():
    u = db.session.get(User, int(get_jwt_identity()))
    if not u or not u.is_active: abort(403)
    return {"access_token": create_access_token(str(u.id))}

@bp.post("/admin/tokens")
@roles("admin")
@limiter.limit("20/minute")
def issue():
    d = NewToken().load(request.get_json(silent=True) or {})
    code = secrets.token_urlsafe(18)
    t = RegToken(code_hash=digest(code), role=d["role"], max_uses=d["max_uses"],
                 issued_by=g.user.id, expires_at=now() + timedelta(days=d["days"]))
    db.session.add(t); db.session.flush()
    audit("token_issued", g.user.id, t.id, role=t.role)
    db.session.commit()
    return {"id": t.id, "token": code}, 201  # plaintext is shown once

@bp.get("/admin/tokens")
@roles("admin")
def list_tokens():
    return [{"id": t.id, "role": t.role, "used": t.used_count, "max": t.max_uses,
             "expires_at": t.expires_at.isoformat(), "revoked": bool(t.revoked_at)}
            for t in db.session.scalars(db.select(RegToken))]

@bp.post("/admin/tokens/<int:i>/revoke")
@roles("admin")
def revoke(i):
    t = db.get_or_404(RegToken, i)
    t.revoked_at = now(); audit("token_revoked", g.user.id, i); db.session.commit()
    return {"ok": True}

@bp.post("/admin/users/<int:i>/<any(approve,suspend):action>")
@roles("admin")
def moderate(i, action):
    u = db.get_or_404(User, i)
    if action == "approve": u.is_verified = True
    else: u.is_active = False
    audit(f"user_{action}", g.user.id, i); db.session.commit()
    return {"ok": True}
