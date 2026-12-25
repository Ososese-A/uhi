import os
from datetime import timedelta

from cryptography.fernet import Fernet
from dotenv import load_dotenv
from werkzeug.security import generate_password_hash

REQUIRED = ("SECRET_KEY", "JWT_SECRET_KEY", "ENCRYPTION_KEY", "MONGO_URI")


def _as_list(value):
    return [item.strip() for item in (value or "").split(",") if item.strip()]


def load_config(app, overrides=None):
    load_dotenv()
    app.config.from_mapping(
        APP_ENV=os.getenv("APP_ENV", "development"),
        SECRET_KEY=os.getenv("SECRET_KEY"),
        JWT_SECRET_KEY=os.getenv("JWT_SECRET_KEY"),
        ENCRYPTION_KEY=os.getenv("ENCRYPTION_KEY"),
        MONGO_URI=os.getenv("MONGO_URI"),
        MONGO_DB_NAME=os.getenv("MONGO_DB_NAME", "uhi"),
        META_APP_SECRET=os.getenv("META_APP_SECRET", ""),
        META_VERIFY_TOKEN=os.getenv("META_VERIFY_TOKEN", ""),
        META_GRAPH_VERSION=os.getenv("META_GRAPH_VERSION", ""),
        FREE_MESSAGES_PER_MONTH=int(os.getenv("FREE_MESSAGES_PER_MONTH", "1000")),
        TRUSTED_HOSTS=_as_list(os.getenv("TRUSTED_HOSTS")) or None,
        CORS_ORIGINS=_as_list(os.getenv("CORS_ORIGINS")),
        PROXY_TRUSTED_HOPS=int(os.getenv("PROXY_TRUSTED_HOPS", "0")),
        MAX_CONTENT_LENGTH=64 * 1024,
        WEBHOOK_MAX_BYTES=4 * 1024 * 1024,
        RATE_LIMIT_ENABLED=True,
        JWT_ACCESS_TOKEN_EXPIRES=timedelta(minutes=15),
        JWT_REFRESH_TOKEN_EXPIRES=timedelta(days=30),
        AUTH_DUMMY_PASSWORD_HASH=generate_password_hash("dummy-credential-not-a-real-account"),
    )
    app.config.update(overrides or {})

    for name in REQUIRED:
        if not app.config[name]:
            raise RuntimeError(f"Could not get the env variable {name}")
    Fernet(app.config["ENCRYPTION_KEY"])
    if app.config["APP_ENV"] not in {"development", "test", "production"}:
        raise RuntimeError("APP_ENV must be development, test or production")
    if "*" in app.config["CORS_ORIGINS"]:
        raise RuntimeError("CORS_ORIGINS must contain explicit origins")
    if app.config["APP_ENV"] == "production":
        for name in ("SECRET_KEY", "JWT_SECRET_KEY"):
            if len(app.config[name]) < 32:
                raise RuntimeError(f"{name} must be at least 32 characters")
        if app.config["SECRET_KEY"] == app.config["JWT_SECRET_KEY"]:
            raise RuntimeError("Use separate application and JWT secrets")
        for name in ("META_APP_SECRET", "META_VERIFY_TOKEN", "META_GRAPH_VERSION", "TRUSTED_HOSTS"):
            if not app.config[name]:
                raise RuntimeError(f"Production requires {name}")
