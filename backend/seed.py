"""DEV ONLY sample data."""
from datetime import timedelta
from werkzeug.security import generate_password_hash as h
from app import create_app
from app.auth import digest
from app.ext import db
from app.models import *

with create_app().app_context():
    if db.session.scalar(db.select(User)): raise SystemExit("already seeded")
    users = {r: User(email=f"{r}@med.test", password_hash=h("ChangeMe123!"), role=r, is_verified=True) for r in ROLES}
    db.session.add_all(users.values()); db.session.flush()
    for r in ROLES[:-1]:
        db.session.add(RegToken(code_hash=digest(f"DEV-{r}"), role=r, issued_by=users["admin"].id,
                                expires_at=now() + timedelta(days=7), max_uses=5))
    for t, p in zip(TYPES, (8, 15, 12)):
        db.session.add(CommissionRule(transaction_type=t, percentage=p))
    for n, p in (("Paracetamol 500mg", "1.50"), ("Amoxicillin 250mg", "4.00"), ("ORS sachet", "0.50")):
        db.session.add(Medicine(pharmacy_id=users["pharmacy"].id, name=n, price=p, stock=100))
    db.session.commit()
    print("Seeded. Password ChangeMe123!, tokens DEV-<role>")
