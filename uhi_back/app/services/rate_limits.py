import hashlib
import time
from datetime import datetime, timedelta, timezone

from flask import current_app, request
from pymongo import ReturnDocument

from app.extensions import mongo

# Path: (requests allowed, seconds)
LIMITS = {
    "/api/auth/register": (5, 3600),
    "/api/auth/login": (10, 900),
    "/api/auth/refresh": (60, 900),
}


def _hit(scope, allowed, seconds):
    window = int(time.time() // seconds)
    key = hashlib.sha256(f"{scope}:{window}".encode()).hexdigest()
    row = mongo.rate_limits.find_one_and_update(
        {"_id": key},
        {
            "$inc": {"count": 1},
            "$setOnInsert": {"expires_at": datetime.now(timezone.utc) + timedelta(seconds=seconds)},
        },
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    return row["count"] <= allowed


def enforce_auth_limits():
    limit = LIMITS.get(request.path)
    if request.method != "POST" or not limit or not current_app.config["RATE_LIMIT_ENABLED"]:
        return None
    scopes = [f"{request.path}:ip:{request.remote_addr}"]
    data = request.get_json(silent=True)
    if isinstance(data, dict) and isinstance(data.get("email"), str):
        scopes.append(f"{request.path}:email:{data['email'].strip().lower()}")
    if all([_hit(scope, *limit) for scope in scopes]):
        return None
    return {"error": {"code": "TOO_MANY_REQUESTS", "message": "Too many tries. Wait a while."}}, 429
