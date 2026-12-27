from datetime import datetime, timezone
from sqlalchemy import event
from .ext import db

ROLES = ("patient", "doctor", "pharmacy", "driver", "admin")
TYPES = ("medicine", "delivery", "consultation")
now = lambda: datetime.now(timezone.utc)
C, M = db.Column, db.Numeric(12, 2)
def fk(t, **kw): return C(db.ForeignKey(t), **kw)

class Base(db.Model):
    __abstract__ = True
    id = C(db.Integer, primary_key=True)
    created_at = C(db.DateTime(timezone=True), default=now, nullable=False)

class User(Base):
    __tablename__ = "users"
    email = C(db.String(120), unique=True, nullable=False)
    password_hash = C(db.String(256), nullable=False)
    role = C(db.String(10), nullable=False)
    is_verified = C(db.Boolean, default=False, nullable=False)
    is_active = C(db.Boolean, default=True, nullable=False)

class RegToken(Base):
    __tablename__ = "registration_tokens"
    code_hash = C(db.String(64), unique=True, nullable=False)
    role = C(db.String(10), nullable=False)
    issued_by = fk("users.id", nullable=False)
    expires_at = C(db.DateTime(timezone=True), nullable=False)
    max_uses = C(db.Integer, default=1, nullable=False)
    used_count = C(db.Integer, default=0, nullable=False)
    revoked_at = C(db.DateTime(timezone=True))

class AuditLog(Base):
    __tablename__ = "audit_logs"
    actor_id = fk("users.id")
    action = C(db.String(40), nullable=False)
    target_id = C(db.Integer)
    meta = C(db.JSON)

class Medicine(Base):
    __tablename__ = "medicines"
    pharmacy_id = fk("users.id", nullable=False)
    name = C(db.String(120), nullable=False)
    price = C(M, nullable=False)
    stock = C(db.Integer, nullable=False)

class Order(Base):
    __tablename__ = "orders"
    patient_id = fk("users.id", nullable=False)
    pharmacy_id = fk("users.id", nullable=False)
    items = C(db.JSON, nullable=False)
    total = C(M, nullable=False)
    status = C(db.String(20), default="pending", nullable=False)
    payment_ref = C(db.String(80), unique=True)

class CommissionRule(Base):
    __tablename__ = "commission_rules"
    transaction_type = C(db.String(20), nullable=False)
    percentage = C(db.Numeric(5, 2), nullable=False)
    active_from = C(db.DateTime(timezone=True), default=now, nullable=False)

class Ledger(Base):
    __tablename__ = "ledger_entries"
    __table_args__ = (db.UniqueConstraint("transaction_type", "ref_id"),)
    transaction_type = C(db.String(20), nullable=False)
    ref_id = C(db.Integer, nullable=False)
    provider_id = fk("users.id", nullable=False)
    gross_amount = C(M, nullable=False)
    platform_commission = C(M, nullable=False)
    provider_payout = C(M, nullable=False)

def _immutable(*_): raise RuntimeError("ledger entries are immutable")
for e in ("before_update", "before_delete"):
    event.listen(Ledger, e, _immutable)
