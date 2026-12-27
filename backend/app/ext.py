from flask_sqlalchemy import SQLAlchemy
from flask_migrate import Migrate
from flask_jwt_extended import JWTManager
from flask_limiter import Limiter
from flask_limiter.util import get_remote_address
db, migrate, jwt = SQLAlchemy(), Migrate(), JWTManager()
limiter = Limiter(get_remote_address, storage_uri="memory://")  # use Redis in production
