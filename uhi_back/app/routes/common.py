from bson import ObjectId
from flask import request


def error_response(code, message, status, fields=None):
    error = {"code": code, "message": message}
    if fields:
        error["fields"] = fields
    return {"error": error}, status


def data_response(data, status=200, **meta):
    response = {"data": data}
    if meta:
        response["meta"] = meta
    return response, status


def request_object():
    data = request.get_json(silent=True)
    return data if isinstance(data, dict) else {}


def clean_text(value, limit):
    """Return trimmed text, or None when it is missing, not text or too long."""
    if not isinstance(value, str) or "\x00" in value:
        return None
    value = value.strip()
    return value if value and len(value) <= limit else None


def object_id(value):
    return ObjectId(value) if ObjectId.is_valid(value) else None
