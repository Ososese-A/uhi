"""Counts chats and sent messages per lawyer per month, for limits and charging."""

from pymongo.errors import DuplicateKeyError

from app.extensions import mongo
from app.services.auth import utcnow


def month_of(moment):
    return moment.strftime("%Y-%m")


def count_chat(lawyer_id, contact_id, moment):
    """A chat is one contact who wrote at least once in the month."""
    try:
        mongo.usage_chats.insert_one(
            {"lawyer_id": lawyer_id, "month": month_of(moment), "contact_id": contact_id}
        )
    except DuplicateKeyError:
        pass


def reserve_message(lawyer, limit):
    """Take one message from the month's allowance. Returns its month, or None at the limit."""
    month = month_of(utcnow())
    key = {"lawyer_id": lawyer["_id"], "month": month}
    if lawyer.get("allow_paid_messages"):
        mongo.usage.update_one(key, {"$inc": {"sent": 1}}, upsert=True)
        return month
    try:
        mongo.usage.update_one(key, {"$setOnInsert": {"sent": 0}}, upsert=True)
    except DuplicateKeyError:
        pass
    taken = mongo.usage.update_one(
        {**key, "sent": {"$lt": limit}}, {"$inc": {"sent": 1}}
    ).modified_count
    return month if taken else None


def release_message(lawyer_id, month):
    mongo.usage.update_one({"lawyer_id": lawyer_id, "month": month}, {"$inc": {"sent": -1}})


def usage_data(lawyer, limit):
    month = month_of(utcnow())
    key = {"lawyer_id": lawyer["_id"], "month": month}
    row = mongo.usage.find_one(key) or {}
    return {
        "month": month,
        "chats": mongo.usage_chats.count_documents(key),
        "messages_sent": row.get("sent", 0),
        "free_messages": limit,
        "allow_paid_messages": bool(lawyer.get("allow_paid_messages")),
    }
