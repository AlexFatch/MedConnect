import os
from pathlib import Path
from dotenv import load_dotenv
from flask import Flask
from flask_cors import CORS
from marshmallow import ValidationError
from .ext import db, migrate, jwt, limiter

OPTIONAL = ("PAYNOW_INTEGRATION_ID", "PAYNOW_INTEGRATION_KEY", "PAYNOW_AUTH_EMAIL",
            "PAYNOW_RESULT_URL", "LIVEKIT_URL", "LIVEKIT_API_KEY", "LIVEKIT_API_SECRET")

def create_app(test_config=None):
    app = Flask(__name__)
    if test_config:
        app.config.update(test_config)
    else:
        load_dotenv(Path(__file__).resolve().parents[2] / ".env")
        app.config.update(
            SQLALCHEMY_DATABASE_URI=os.environ["DATABASE_URL"],
            JWT_SECRET_KEY=os.environ["SECRET_KEY"],
            WEBHOOK_SECRET=os.environ["WEBHOOK_SECRET"],
            **{k: os.getenv(k) for k in OPTIONAL})
    db.init_app(app); migrate.init_app(app, db); jwt.init_app(app); limiter.init_app(app)
    CORS(app, origins=os.getenv("CORS_ORIGINS", "").split(","))
    from .auth import bp as auth
    from .api import bp as api
    from .deliveries import bp as deliveries
    from .reads import bp as reads
    from .clinic import bp as clinic
    from .prescriptions import bp as rx
    from .admin import bp as admin
    from .payments import bp as payments
    from .account import bp as account
    from .chat import bp as im
    from .calls import bp as calls
    for bp in (auth, api, deliveries, reads, clinic, rx, admin, payments, account, im, calls):
        app.register_blueprint(bp, url_prefix="/api/v1")
    app.register_error_handler(ValidationError, lambda e: ({"errors": e.messages}, 422))
    app.get("/health")(lambda: {"ok": True})
    return app