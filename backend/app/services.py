import hashlib, hmac
from decimal import Decimal, ROUND_HALF_UP
from .ext import db
from .models import AuditLog, CommissionRule, Ledger, now

CENT = Decimal("0.01")

def audit(action, actor=None, target=None, **meta):
    db.session.add(AuditLog(action=action, actor_id=actor, target_id=target, meta=meta))

def split(gross, pct):
    gross = Decimal(gross).quantize(CENT, ROUND_HALF_UP)
    fee = (gross * Decimal(pct) / 100).quantize(CENT, ROUND_HALF_UP)
    return gross, fee, gross - fee

def record(kind, ref_id, provider_id, gross):
    rule = db.session.scalars(db.select(CommissionRule)
        .where(CommissionRule.transaction_type == kind, CommissionRule.active_from <= now())
        .order_by(CommissionRule.active_from.desc(), CommissionRule.id.desc()).limit(1)).first()
    if not rule:
        raise LookupError(f"no commission rule for {kind}")
    g, fee, net = split(gross, rule.percentage)
    entry = Ledger(transaction_type=kind, ref_id=ref_id, provider_id=provider_id,
                   gross_amount=g, platform_commission=fee, provider_payout=net)
    db.session.add(entry)
    return entry

class SandboxPayments:
    """MOCK adapter: replace with Paynow / EcoCash / InnBucks, using each provider's own signature scheme."""
    def __init__(self, secret): self.secret = secret.encode()
    def sign(self, body): return hmac.new(self.secret, body, hashlib.sha256).hexdigest()
    def verify(self, body, sig): return hmac.compare_digest(self.sign(body), sig or "")
