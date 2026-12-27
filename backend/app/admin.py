import csv, io
from datetime import datetime, time, timedelta, timezone
from decimal import Decimal
from flask import Blueprint, request, g, Response
from marshmallow import Schema, fields
from .auth import roles
from .ext import db
from .models import Ledger, CommissionRule, AuditLog, User, TYPES, now
from .services import audit

bp = Blueprint("admin", __name__)
CAT = timezone(timedelta(hours=2))  # Harare time, so "today" means the local day

class Range(Schema):
    start = fields.Date()
    end = fields.Date()

def entries():
    d = Range().load(request.args)
    edge = lambda day: datetime.combine(day, time.min, CAT).astimezone(timezone.utc)
    q = db.select(Ledger).order_by(Ledger.id)
    if "start" in d: q = q.where(Ledger.created_at >= edge(d["start"]))
    if "end" in d: q = q.where(Ledger.created_at < edge(d["end"] + timedelta(days=1)))
    return db.session.scalars(q).all()

def rate(kind):
    return db.session.scalar(db.select(CommissionRule.percentage)
        .where(CommissionRule.transaction_type == kind, CommissionRule.active_from <= now())
        .order_by(CommissionRule.active_from.desc(), CommissionRule.id.desc()).limit(1))

@bp.get("/admin/summary")
@roles("admin")
def summary():
    found = entries()
    out = []
    for kind in TYPES:
        rows = [e for e in found if e.transaction_type == kind]
        total = lambda col: str(sum((getattr(e, col) for e in rows), Decimal("0.00")))
        r = rate(kind)
        out.append({"type": kind, "count": len(rows), "rate": None if r is None else str(r),
                    "gross": total("gross_amount"), "commission": total("platform_commission"),
                    "payout": total("provider_payout")})
    return out

@bp.get("/admin/export.csv")
@roles("admin")
def export():
    buf = io.StringIO()
    w = csv.writer(buf)
    w.writerow(["id", "date_utc", "type", "reference", "provider_id", "gross", "commission", "payout"])
    for e in entries():
        w.writerow([e.id, e.created_at.isoformat(), e.transaction_type, e.ref_id, e.provider_id,
                    e.gross_amount, e.platform_commission, e.provider_payout])
    audit("ledger_exported", g.user.id); db.session.commit()
    return Response(buf.getvalue(), mimetype="text/csv")

@bp.post("/admin/users/<int:i>/reactivate")
@roles("admin")
def reactivate(i):
    db.get_or_404(User, i).is_active = True
    audit("user_reactivate", g.user.id, i); db.session.commit()
    return {"ok": True}

@bp.get("/admin/audit")
@roles("admin")
def activity():
    q = db.select(AuditLog).order_by(AuditLog.id.desc()).limit(100)
    return [{"action": a.action, "actor": a.actor_id, "target": a.target_id, "at": a.created_at.isoformat()}
            for a in db.session.scalars(q)]
