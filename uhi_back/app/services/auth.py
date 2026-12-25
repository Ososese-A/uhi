from datetime import datetime, timezone
from functools import wraps
from uuid import uuid4

from bson import ObjectId
from flask import current_app, g
from flask_jwt_extended import (
    create_access_token,
    create_refresh_token,
    get_jwt,
    get_jwt_identity,
    jwt_required,
)

from app.extensions import jwt, mongo


def utcnow():
    return datetime.now(timezone.utc)


def _tokens(lawyer_id, session_id, refresh_id):
    claims = {"sid": session_id}
    return {
        "access_token": create_access_token(str(lawyer_id), additional_claims=claims),
        "refresh_token": create_refresh_token(
            str(lawyer_id), additional_claims={**claims, "rid": refresh_id}
        ),
    }


def start_session(lawyer_id):
    session_id, refresh_id = str(uuid4()), str(uuid4())
    mongo.sessions.insert_one(
        {
            "_id": session_id,
            "lawyer_id": lawyer_id,
            "refresh_id": refresh_id,
            "expires_at": utcnow() + current_app.config["JWT_REFRESH_TOKEN_EXPIRES"],
        }
    )
    return _tokens(lawyer_id, session_id, refresh_id)


def refresh_session():
    """Swap a refresh token for a new pair. Reusing an old one ends the session."""
    claims = get_jwt()
    refresh_id = str(uuid4())
    changed = mongo.sessions.update_one(
        {"_id": claims["sid"], "refresh_id": claims.get("rid")},
        {
            "$set": {
                "refresh_id": refresh_id,
                "expires_at": utcnow() + current_app.config["JWT_REFRESH_TOKEN_EXPIRES"],
            }
        },
    ).modified_count
    if not changed:
        end_session(claims["sid"])
        return None
    return _tokens(ObjectId(get_jwt_identity()), claims["sid"], refresh_id)


def end_session(session_id):
    mongo.sessions.delete_one({"_id": session_id})


@jwt.token_in_blocklist_loader
def token_is_revoked(_header, claims):
    session = mongo.sessions.find_one({"_id": claims.get("sid")})
    return (
        not session
        or str(session["lawyer_id"]) != claims.get("sub")
        or session["expires_at"] <= utcnow()
    )


def login_required(function):
    @wraps(function)
    @jwt_required()
    def wrapper(*args, **kwargs):
        lawyer = mongo.lawyers.find_one({"_id": ObjectId(get_jwt_identity())})
        if not lawyer:
            return _failure("ACCOUNT_UNAVAILABLE", "Account is unavailable.")
        g.lawyer = lawyer
        return function(*args, **kwargs)

    return wrapper


def _failure(code, message):
    return {"error": {"code": code, "message": message}}, 401


@jwt.expired_token_loader
def expired_token_callback(_header, _claims):
    return _failure("TOKEN_EXPIRED", "The token has expired.")


@jwt.invalid_token_loader
def invalid_token_callback(_reason):
    return _failure("INVALID_TOKEN", "The token is invalid.")


@jwt.unauthorized_loader
def missing_token_callback(_reason):
    return _failure("AUTHENTICATION_REQUIRED", "Authentication is required.")


@jwt.revoked_token_loader
def revoked_token_callback(_header, _claims):
    return _failure("SESSION_REVOKED", "Sign in again.")
