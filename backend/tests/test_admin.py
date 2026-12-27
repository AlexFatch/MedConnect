from app.ext import db
from app.models import Ledger
from .test_core import client, auth

def test_summary_and_access(client):
    for ref, gross, fee, net in ((1, "10.00", "1.00", "9.00"), (2, "5.50", "0.55", "4.95")):
        db.session.add(Ledger(transaction_type="medicine", ref_id=ref, provider_id=3,
                              gross_amount=gross, platform_commission=fee, provider_payout=net))
    db.session.commit()
    assert client.get("/api/v1/admin/summary", headers=auth(client, "patient")).status_code == 403
    h = auth(client, "admin")
    med = client.get("/api/v1/admin/summary", headers=h).json[0]
    assert (med["count"], med["gross"], med["commission"], med["payout"]) == (2, "15.50", "1.55", "13.95")
    old = client.get("/api/v1/admin/summary?end=2000-01-01", headers=h).json[0]
    assert old["count"] == 0
