"""The only place that talks to WhatsApp, so other products can reuse it."""

import hashlib
import hmac
from urllib.parse import quote

import requests
from flask import current_app

from app.services.crypto import decrypt


class SendRejected(Exception):
    """WhatsApp refused the message, so it was not sent."""


class SendUncertain(Exception):
    """The connection failed midway. The message may or may not have been sent."""


def signature_is_valid(body, header):
    secret = current_app.config["META_APP_SECRET"]
    if not secret or not header:
        return False
    expected = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected.encode(), header.encode("utf-8", "replace"))


def recipient(contact):
    if contact.get("wa_id"):
        return {"to": contact["wa_id"]}
    return {"recipient": contact["user_id"]}


def send_text(number, contact, text):
    version = current_app.config["META_GRAPH_VERSION"]
    if not version:
        raise SendRejected("META_GRAPH_VERSION is not set")
    try:
        response = requests.post(
            f"https://graph.facebook.com/{version}/{number['phone_number_id']}/messages",
            headers={"Authorization": f"Bearer {decrypt(number['token'])}"},
            json={
                "messaging_product": "whatsapp",
                "recipient_type": "individual",
                **recipient(contact),
                "type": "text",
                "text": {"body": text},
            },
            timeout=15,
            allow_redirects=False,
        )
    except requests.ConnectTimeout:
        raise SendRejected("could not connect") from None
    except requests.RequestException:
        raise SendUncertain() from None
    if response.status_code >= 500:
        raise SendUncertain()
    if response.status_code != 200:
        raise SendRejected(f"status {response.status_code}")
    try:
        return response.json()["messages"][0]["id"]
    except (ValueError, KeyError, IndexError, TypeError):
        raise SendUncertain() from None


def handoff_link(contact, text):
    """Open WhatsApp with the reply written, for numbers that are not connected."""
    return f"https://wa.me/{contact['wa_id']}?text={quote(text)}" if contact.get("wa_id") else None
