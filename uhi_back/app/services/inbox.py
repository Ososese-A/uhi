"""Messages from WhatsApp are saved first, then processed by the worker.

Nothing is dropped when processing fails. The saved copy stays and is tried again.
People marked as ignored are filtered out before anything is saved.
"""

import json
from datetime import datetime, timedelta, timezone

from flask import current_app
from pymongo import ReturnDocument, UpdateOne
from pymongo.errors import DuplicateKeyError

from app.extensions import mongo
from app.services import whatsapp
from app.services.auth import utcnow
from app.services.contacts import find_contact, save_contact
from app.services.crypto import decrypt, encrypt
from app.services.office import office_state
from app.services.usage import count_chat, release_message, reserve_message

STATUS_ORDER = {"sending": 0, "uncertain": 0, "sent": 1, "delivered": 2, "read": 3, "failed": 4}
NOTICE_MAX_AGE = timedelta(hours=1)
REPLY_WINDOW = timedelta(hours=24)
SKIPPED_TYPES = {"reaction", "system"}


class NotReady(Exception):
    """Something this item depends on has not been saved yet."""


def _split(value, field):
    """Turn one webhook change into (kind, message, person) items."""
    people = {}
    for person in value.get("contacts", []):
        for key in (person.get("wa_id"), person.get("user_id")):
            if key:
                people[key] = person

    if field == "messages":
        for message in value.get("messages", []):
            user_id, wa_id = message.get("from_user_id"), message.get("from")
            person = people.get(wa_id) or people.get(user_id) or {}
            name = (person.get("profile") or {}).get("name")
            yield "message", message, {"wa_id": wa_id, "user_id": user_id, "name": name}
        for status in value.get("statuses", []):
            yield "status", status, {}
    elif field == "smb_message_echoes":
        for message in value.get("message_echoes", []):
            yield (
                "echo",
                message,
                {"wa_id": message.get("to"), "user_id": message.get("to_user_id")},
            )
    elif field == "history":
        for chunk in value.get("history", []):
            for thread in chunk.get("threads", []):
                context = thread.get("context") or {}
                person = {
                    "wa_id": context.get("wa_id") or thread.get("id"),
                    "user_id": context.get("user_id"),
                }
                for message in thread.get("messages", []):
                    yield "history", message, person


def receive(payload):
    """Save every message in a webhook call. Returns how many were saved."""
    now = utcnow()
    writes = []
    for entry in payload.get("entry", []):
        for change in entry.get("changes", []):
            value = change.get("value") or {}
            phone_number_id = (value.get("metadata") or {}).get("phone_number_id")
            number = phone_number_id and mongo.numbers.find_one(
                {"phone_number_id": phone_number_id}
            )
            if not number:
                continue
            for kind, message, person in _split(value, change.get("field")):
                if (
                    not message.get("id")
                    or message.get("group_id")
                    or message.get("type") in SKIPPED_TYPES
                ):
                    continue
                if kind != "status" and _is_ignored(number["lawyer_id"], person):
                    continue
                key = f"{kind}:{phone_number_id}:{message['id']}:{message.get('status', '')}"
                item = {"kind": kind, "message": message, "person": person}
                writes.append(
                    UpdateOne(
                        {"key": key},
                        {
                            "$setOnInsert": {
                                "lawyer_id": number["lawyer_id"],
                                "payload": encrypt(json.dumps(item)),
                                "attempts": 0,
                                "next_attempt_at": now,
                            }
                        },
                        upsert=True,
                    )
                )
    if writes:
        mongo.inbound.bulk_write(writes, ordered=False)
    return len(writes)


def _is_ignored(lawyer_id, person):
    contact = find_contact(lawyer_id, person.get("wa_id"), person.get("user_id"))
    return bool(contact and contact["kind"] == "ignored")


def process_waiting(limit=200):
    """Process saved messages that are due. Returns how many succeeded."""
    done = 0
    for _ in range(limit):
        now = utcnow()
        # Claiming moves the item a minute ahead, so a crash only delays it.
        item = mongo.inbound.find_one_and_update(
            {"next_attempt_at": {"$lte": now}},
            {"$set": {"next_attempt_at": now + timedelta(minutes=1)}, "$inc": {"attempts": 1}},
            sort=[("next_attempt_at", 1)],
            return_document=ReturnDocument.AFTER,
        )
        if not item:
            break
        try:
            _process(item)
        except Exception as error:
            wait = timedelta(seconds=min(60 * 2 ** min(item["attempts"], 6), 3600))
            mongo.inbound.update_one(
                {"_id": item["_id"]}, {"$set": {"next_attempt_at": utcnow() + wait}}
            )
            current_app.logger.error(
                "inbound_failed id=%s attempts=%s kind=%s",
                item["_id"],
                item["attempts"],
                type(error).__name__,
            )
            continue
        mongo.inbound.delete_one({"_id": item["_id"]})
        done += 1
    return done


def _process(item):
    data = json.loads(decrypt(item["payload"]))
    message, person = data["message"], data["person"]
    if data["kind"] == "status":
        return _apply_status(item, message)

    lawyer = mongo.lawyers.find_one({"_id": item["lawyer_id"]})
    if not lawyer or _is_ignored(lawyer["_id"], person):
        return None
    contact = save_contact(
        lawyer["_id"], person.get("wa_id"), person.get("user_id"), person.get("name")
    )
    sent_at = datetime.fromtimestamp(int(message["timestamp"]), timezone.utc)
    incoming = data["kind"] == "message" or (
        data["kind"] == "history"
        and (message.get("from") or message.get("from_user_id"))
        in {person.get("wa_id"), person.get("user_id")}
    )
    text, attachment = _content(message)
    row = {
        "lawyer_id": lawyer["_id"],
        "contact_id": contact["_id"],
        "wa_message_id": message["id"],
        "direction": "in" if incoming else "out",
        "source": {"message": "client", "echo": "phone", "history": "history"}[data["kind"]],
        "type": message.get("type", "unsupported"),
        "text": encrypt(text) if text else None,
        "attachment": attachment,
        "status": "received" if incoming else "sent",
        "sent_at": sent_at,
    }
    try:
        mongo.messages.insert_one(row)
    except DuplicateKeyError:
        # Already saved. The steps below are safe to repeat after a crash.
        pass
    _touch(contact, text or f"[{row['type']}]", sent_at, incoming)
    if data["kind"] == "message":
        count_chat(lawyer["_id"], contact["_id"], sent_at)
        _send_closed_notice(lawyer, contact, sent_at)
    return None


def _content(message):
    kind = message.get("type")
    body = message.get(kind) if isinstance(message.get(kind), dict) else {}
    text = body.get("body") or body.get("caption") or body.get("text")
    if kind == "interactive":
        text = next((v.get("title") for v in body.values() if isinstance(v, dict)), None)
    attachment = None
    if body.get("id") and kind in {"image", "document", "audio", "video", "sticker"}:
        filename = body.get("filename")
        attachment = {
            "media_id": body["id"],
            "mime_type": body.get("mime_type"),
            "filename": encrypt(filename) if filename else None,
        }
    return text, attachment


def _touch(contact, text, sent_at, incoming):
    if incoming:
        mongo.contacts.update_one({"_id": contact["_id"]}, {"$max": {"last_inbound_at": sent_at}})
    mongo.contacts.update_one(
        {
            "_id": contact["_id"],
            "$or": [
                {"last_message_at": {"$exists": False}},
                {"last_message_at": {"$lte": sent_at}},
            ],
        },
        {
            "$set": {
                "last_message_at": sent_at,
                "last_text": encrypt(text[:200]),
                "waiting_on": "lawyer" if incoming else "client",
            }
        },
    )


def _apply_status(item, status):
    state = status.get("status")
    if state not in STATUS_ORDER:
        return
    message = mongo.messages.find_one(
        {"lawyer_id": item["lawyer_id"], "wa_message_id": status["id"]}
    )
    if not message:
        # A receipt can arrive before the sent message is saved.
        if item["attempts"] < 5:
            raise NotReady()
        return
    lower = [name for name, rank in STATUS_ORDER.items() if rank < STATUS_ORDER[state]]
    mongo.messages.update_one(
        {"_id": message["_id"], "status": {"$in": lower}}, {"$set": {"status": state}}
    )


def _send_closed_notice(lawyer, contact, sent_at):
    """Send the lawyer's own closed notice, at most once per closed period per person."""
    now, office = utcnow(), lawyer["office"]
    if not office["notice_enabled"] or now - sent_at > NOTICE_MAX_AGE:
        return
    is_open, opens_at = office_state(office, now)
    if is_open:
        return
    period = opens_at.isoformat() if opens_at else "never"
    claimed = mongo.contacts.update_one(
        {"_id": contact["_id"], "notice_for": {"$ne": period}}, {"$set": {"notice_for": period}}
    ).modified_count
    if claimed:
        # The client is still waiting for the lawyer, so waiting_on does not change.
        deliver(lawyer, contact, office["notice"], source="notice")


def can_reply(contact):
    last = contact.get("last_inbound_at")
    return bool(last and utcnow() - last < REPLY_WINDOW)


def deliver(lawyer, contact, text, source, client_ref=None):
    """Send one message. Returns (message, error code)."""
    number = mongo.numbers.find_one({"lawyer_id": lawyer["_id"]})
    if not number or not number.get("phone_number_id"):
        return None, "NUMBER_NOT_CONNECTED"
    row = {
        "lawyer_id": lawyer["_id"],
        "contact_id": contact["_id"],
        "direction": "out",
        "source": source,
        "type": "text",
        "text": encrypt(text),
        "attachment": None,
        "status": "sending",
        "sent_at": utcnow(),
    }
    if client_ref:
        row["client_ref"] = client_ref
    try:
        mongo.messages.insert_one(row)
    except DuplicateKeyError:
        # The app retried a reply it already sent.
        return mongo.messages.find_one({"lawyer_id": lawyer["_id"], "client_ref": client_ref}), None
    month = reserve_message(lawyer, current_app.config["FREE_MESSAGES_PER_MONTH"])
    if not month:
        mongo.messages.delete_one({"_id": row["_id"]})
        return None, "MESSAGE_LIMIT_REACHED"
    changes = {}
    try:
        changes = {"wa_message_id": whatsapp.send_text(number, contact, text), "status": "sent"}
    except whatsapp.SendRejected as error:
        release_message(lawyer["_id"], month)
        changes = {"status": "failed"}
        current_app.logger.warning("send_rejected reason=%s", error)
    except whatsapp.SendUncertain:
        # Never resent automatically, because the client may already have it.
        changes = {"status": "uncertain"}
    mongo.messages.update_one({"_id": row["_id"]}, {"$set": changes})
    if source == "app" and changes["status"] != "failed":
        _touch(contact, text, row["sent_at"], incoming=False)
    return {**row, **changes}, None
