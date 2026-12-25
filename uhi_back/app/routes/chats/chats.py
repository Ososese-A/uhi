import re

from bson import ObjectId
from flask import g, request
from flask_restful import Resource

from app.extensions import mongo
from app.routes.common import (
    clean_text,
    data_response,
    error_response,
    object_id,
    request_object,
)
from app.services.auth import login_required
from app.services.contacts import KINDS, contact_data, find_contact, save_contact
from app.services.crypto import decrypt
from app.services.inbox import can_reply, deliver
from app.services.whatsapp import handoff_link

ERRORS = {
    "MESSAGE_LIMIT_REACHED": "This month's free messages are used up.",
    "NUMBER_NOT_CONNECTED": "This number is not connected, so open WhatsApp to send.",
}


def message_data(message):
    attachment = message.get("attachment")
    if attachment:
        name = attachment.get("filename")
        attachment = {
            "mime_type": attachment.get("mime_type"),
            "filename": decrypt(name) if name else None,
        }
    return {
        "id": str(message["_id"]),
        "direction": message["direction"],
        "source": message["source"],
        "type": message["type"],
        "text": decrypt(message["text"]) if message.get("text") else None,
        "attachment": attachment,
        "status": message["status"],
        "sent_at": message["sent_at"].isoformat(),
    }


def own_contact(contact_id):
    contact_id = object_id(contact_id)
    return contact_id and mongo.contacts.find_one({"_id": contact_id, "lawyer_id": g.lawyer["_id"]})


def not_found():
    return error_response("CHAT_NOT_FOUND", "Chat was not found.", 404)


class Chats(Resource):
    @login_required
    def get(self):
        kind = request.args.get("kind")
        if kind is not None and kind not in KINDS:
            return error_response("VALIDATION_ERROR", "Choose new, client or ignored.", 422)
        rows = (
            mongo.contacts.find({"lawyer_id": g.lawyer["_id"], "kind": kind or {"$ne": "ignored"}})
            .sort([("last_message_at", -1), ("_id", -1)])
            .limit(500)
        )
        return data_response([contact_data(row) for row in rows])

    @login_required
    def post(self):
        """Add someone before they write, mostly so they can be ignored from the start."""
        data = request_object()
        phone = data.get("phone")
        phone = re.sub(r"[\s()+-]", "", phone) if isinstance(phone, str) else ""
        if not re.fullmatch(r"[1-9][0-9]{7,14}", phone) or data.get("kind") not in KINDS:
            return error_response("VALIDATION_ERROR", "Give a full phone number and a kind.", 422)
        if find_contact(g.lawyer["_id"], phone, None):
            return error_response("CONTACT_EXISTS", "This person is already in Uhi.", 409)
        contact = save_contact(
            g.lawyer["_id"], phone, None, clean_text(data.get("name"), 120), data["kind"]
        )
        return data_response(contact_data(contact), 201)


class Chat(Resource):
    @login_required
    def patch(self, contact_id):
        contact = own_contact(contact_id)
        if not contact:
            return not_found()
        data, changes = request_object(), {}
        if "kind" in data:
            if data["kind"] not in KINDS:
                return error_response("VALIDATION_ERROR", "Choose new, client or ignored.", 422)
            changes["kind"] = data["kind"]
        if "name" in data:
            changes["name"] = clean_text(data["name"], 120)
            if not changes["name"]:
                return error_response("VALIDATION_ERROR", "Enter a name.", 422)
        if not changes:
            return error_response("VALIDATION_ERROR", "Nothing to change.", 422)
        mongo.contacts.update_one({"_id": contact["_id"]}, {"$set": changes})
        return data_response(contact_data({**contact, **changes}))


class Messages(Resource):
    @login_required
    def get(self, contact_id):
        contact = own_contact(contact_id)
        if not contact:
            return not_found()
        query = {"contact_id": contact["_id"], "lawyer_id": g.lawyer["_id"]}
        before = request.args.get("before")
        if before:
            point = ObjectId.is_valid(before) and mongo.messages.find_one(
                {**query, "_id": ObjectId(before)}
            )
            if not point:
                return error_response("VALIDATION_ERROR", "Use a message id from this chat.", 422)
            query["$or"] = [
                {"sent_at": {"$lt": point["sent_at"]}},
                {"sent_at": point["sent_at"], "_id": {"$lt": point["_id"]}},
            ]
        rows = list(mongo.messages.find(query).sort([("sent_at", -1), ("_id", -1)]).limit(51))
        return data_response(
            [message_data(row) for row in reversed(rows[:50])],
            has_more=len(rows) > 50,
            can_reply=can_reply(contact),
        )

    @login_required
    def post(self, contact_id):
        """Send a reply the lawyer has read and approved."""
        contact = own_contact(contact_id)
        if not contact:
            return not_found()
        data = request_object()
        text = clean_text(data.get("text"), 4096)
        client_ref = clean_text(data.get("client_ref"), 64)
        if not text or not client_ref:
            return error_response("VALIDATION_ERROR", "Give the text and a client_ref.", 422)
        already_sent = mongo.messages.find_one(
            {"lawyer_id": g.lawyer["_id"], "client_ref": client_ref}
        )
        if already_sent:
            return data_response(message_data(already_sent))
        number = mongo.numbers.find_one({"lawyer_id": g.lawyer["_id"]}) or {}
        if number.get("phone_number_id") and not can_reply(contact):
            return error_response(
                "REPLY_WINDOW_CLOSED",
                "WhatsApp allows replies here for 24 hours after the client's last message.",
                409,
            )
        message, code = deliver(g.lawyer, contact, text, "app", client_ref)
        if code == "NUMBER_NOT_CONNECTED":
            body, status = error_response(code, ERRORS[code], 409)
            body["error"]["open_whatsapp"] = handoff_link(contact, text)
            return body, status
        if code:
            return error_response(code, ERRORS[code], 409)
        return data_response(message_data(message), 201)


def register_routes(api):
    api.add_resource(Chats, "/api/chats")
    api.add_resource(Chat, "/api/chats/<string:contact_id>")
    api.add_resource(Messages, "/api/chats/<string:contact_id>/messages")
