"""The WhatsApp number a lawyer uses: a new one for clients, or the one they have."""

from app.extensions import mongo
from app.services.auth import utcnow
from app.services.crypto import encrypt


def number_data(number):
    if not number:
        return None
    return {
        "mode": number["mode"],
        "phone": number["phone"],
        "connected": bool(number.get("phone_number_id")),
    }


def choose(lawyer_id, mode, phone):
    same = {"lawyer_id": lawyer_id, "mode": mode, "phone": phone}
    number = mongo.numbers.find_one(same)
    if number:
        return number
    mongo.numbers.update_one(
        {"lawyer_id": lawyer_id},
        {
            "$set": {"mode": mode, "phone": phone, "updated_at": utcnow()},
            # A different number must be connected again.
            "$unset": {"phone_number_id": "", "token": ""},
        },
        upsert=True,
    )
    return mongo.numbers.find_one({"lawyer_id": lawyer_id})


def link(email, phone_number_id, token):
    lawyer = mongo.lawyers.find_one({"email": email.strip().lower()})
    number = lawyer and mongo.numbers.find_one({"lawyer_id": lawyer["_id"]})
    if not number:
        raise ValueError("This lawyer has not chosen a number yet.")
    if mongo.numbers.find_one({"phone_number_id": phone_number_id, "_id": {"$ne": number["_id"]}}):
        raise ValueError("Another lawyer already uses this phone number id.")
    mongo.numbers.update_one(
        {"_id": number["_id"]},
        {"$set": {"phone_number_id": phone_number_id, "token": encrypt(token)}},
    )
