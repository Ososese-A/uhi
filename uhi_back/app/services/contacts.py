"""People who write to a lawyer. Each one is a new enquiry, a client or ignored."""

from pymongo.errors import DuplicateKeyError

from app.extensions import mongo
from app.services.auth import utcnow
from app.services.crypto import decrypt

KINDS = ("new", "client", "ignored")


def contact_data(contact):
    last_text = contact.get("last_text")
    return {
        "id": str(contact["_id"]),
        "name": contact.get("name"),
        "phone": f"+{contact['wa_id']}" if contact.get("wa_id") else None,
        "kind": contact["kind"],
        "waiting_on": contact.get("waiting_on"),
        "last_message": decrypt(last_text) if last_text else None,
        "last_message_at": _iso(contact.get("last_message_at")),
    }


def _iso(moment):
    return moment.isoformat() if moment else None


def find_contact(lawyer_id, wa_id, user_id):
    """Find a person by phone number or user id, joining two records if both exist."""
    ids = [{field: value} for field, value in (("wa_id", wa_id), ("user_id", user_id)) if value]
    if not ids:
        return None
    found = list(mongo.contacts.find({"lawyer_id": lawyer_id, "$or": ids}).sort("_id", 1))
    if len(found) == 2:
        return _join(*found)
    return found[0] if found else None


def _join(keep, extra):
    mongo.messages.update_many({"contact_id": extra["_id"]}, {"$set": {"contact_id": keep["_id"]}})
    changes = {
        field: extra[field]
        for field in ("wa_id", "user_id", "name")
        if extra.get(field) and not keep.get(field)
    }
    # An ignored person stays ignored. A person marked as a client stays a client.
    changes["kind"] = max(keep["kind"], extra["kind"], key=KINDS.index)
    newest = max(
        (row for row in (keep, extra) if row.get("last_message_at")),
        key=lambda row: row["last_message_at"],
        default=keep,
    )
    for field in ("last_message_at", "last_text", "waiting_on"):
        if newest.get(field):
            changes[field] = newest[field]
    inbound = [row["last_inbound_at"] for row in (keep, extra) if row.get("last_inbound_at")]
    if inbound:
        changes["last_inbound_at"] = max(inbound)
    mongo.contacts.delete_one({"_id": extra["_id"]})
    mongo.contacts.update_one({"_id": keep["_id"]}, {"$set": changes})
    return {**keep, **changes}


def save_contact(lawyer_id, wa_id, user_id, name=None, kind="new"):
    """Return the person's record, creating it or adding newly learned details."""
    contact = find_contact(lawyer_id, wa_id, user_id)
    if not contact:
        row = {"lawyer_id": lawyer_id, "kind": kind, "created_at": utcnow()}
        row.update({k: v for k, v in (("wa_id", wa_id), ("user_id", user_id), ("name", name)) if v})
        try:
            mongo.contacts.insert_one(row)
            return row
        except DuplicateKeyError:
            contact = find_contact(lawyer_id, wa_id, user_id)
    learned = {
        field: value
        for field, value in (("wa_id", wa_id), ("user_id", user_id), ("name", name))
        if value and not contact.get(field)
    }
    if learned:
        mongo.contacts.update_one({"_id": contact["_id"]}, {"$set": learned})
    return {**contact, **learned}
