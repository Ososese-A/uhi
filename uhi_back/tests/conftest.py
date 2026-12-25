import hashlib
import hmac
import json
import os
import time
from uuid import uuid4

import pytest
from cryptography.fernet import Fernet

from app import create_app
from app.extensions import mongo
from app.services import inbox, numbers, whatsapp
from app.services.office import office_state

META_SECRET = "test-meta-secret"
NUMBER_ID = "1000"
CLIENT = "2348011111111"


@pytest.fixture(scope="session")
def app():
    name = f"uhi_{uuid4().hex[:8]}_test"
    app = create_app(
        {
            "TESTING": True,
            "APP_ENV": "test",
            "SECRET_KEY": "test-secret-key-that-is-long-enough-123",
            "JWT_SECRET_KEY": "test-jwt-secret-key-that-is-long-enough-123",
            "ENCRYPTION_KEY": Fernet.generate_key().decode(),
            "MONGO_URI": os.getenv("TEST_MONGO_URI", "mongodb://127.0.0.1:27017/"),
            "MONGO_DB_NAME": name,
            "META_APP_SECRET": META_SECRET,
            "META_VERIFY_TOKEN": "verify-me",
            "META_GRAPH_VERSION": "v26.0",
            "RATE_LIMIT_ENABLED": False,
        }
    )
    with app.app_context():
        mongo.create_indexes()
        yield app
        mongo.client.drop_database(name)


@pytest.fixture(autouse=True)
def clean(app):
    app.config.update(RATE_LIMIT_ENABLED=False, FREE_MESSAGES_PER_MONTH=1000)
    for name in mongo.db.list_collection_names():
        mongo.db[name].delete_many({})


@pytest.fixture(autouse=True)
def steady_clock(monkeypatch):
    """An office with any hours counts as open, so results do not depend on the time of day."""

    def state(office, now):
        return (True, None) if any(office["days"].values()) else office_state(office, now)

    monkeypatch.setattr(inbox, "office_state", state)


@pytest.fixture
def client(app):
    return app.test_client()


@pytest.fixture
def sent(monkeypatch):
    """Record what would go to WhatsApp instead of sending it."""
    calls = []

    def send_text(number, contact, text):
        calls.append((contact.get("wa_id") or contact.get("user_id"), text))
        return f"wamid.out{len(calls)}"

    monkeypatch.setattr(whatsapp, "send_text", send_text)
    return calls


class Lawyer:
    def __init__(self, client, email):
        self.client, self.email = client, email
        body = {
            "email": email,
            "password": "a-good-password",
            "name": "Ada Obi",
            "country": "ng",
            "practice_area": "Property",
            "enrolment_number": "SCN000001",
        }
        response = client.post("/api/auth/register", json=body)
        assert response.status_code == 201
        self.tokens = response.json["data"]
        self.headers = {"Authorization": f"Bearer {self.tokens['access_token']}"}

    def call(self, method, path, **body):
        return self.client.open(path, method=method, json=body or None, headers=self.headers)

    def connect(self, phone_number_id=NUMBER_ID, phone="+2348099999999"):
        self.call("PUT", "/api/me/number", mode="new", phone=phone)
        numbers.link(self.email, phone_number_id, "token")

    def hours(self, day):
        """Give every day the same hours. None means closed."""
        days = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
        response = self.call(
            "PUT",
            "/api/me/office",
            timezone="Africa/Lagos",
            days=dict.fromkeys(days, day),
            notice="We are closed.",
            notice_enabled=True,
        )
        assert response.status_code == 200

    def chats(self, query=""):
        return self.call("GET", f"/api/chats{query}").json["data"]


@pytest.fixture
def lawyer(client):
    row = Lawyer(client, "ada@example.com")
    row.connect()
    return row


@pytest.fixture
def other(client):
    row = Lawyer(client, "bola@example.com")
    row.connect("2000", "+2348088888888")
    return row


@pytest.fixture
def hook(client):
    def send(value, field="messages", number_id=NUMBER_ID, process=True):
        value = {"metadata": {"phone_number_id": number_id}, **value}
        payload = {"entry": [{"changes": [{"field": field, "value": value}]}]}
        body = json.dumps(payload).encode()
        signature = hmac.new(META_SECRET.encode(), body, hashlib.sha256).hexdigest()
        response = client.post(
            "/api/webhooks/whatsapp",
            data=body,
            content_type="application/json",
            headers={"X-Hub-Signature-256": f"sha256={signature}"},
        )
        if process:
            inbox.process_waiting()
        return response

    return send


@pytest.fixture
def write(hook):
    """A client writes to the lawyer."""

    def send(text="Good morning", message_id=None, wa_id=CLIENT, user_id=None, age=0, **options):
        message = {
            "id": message_id or f"wamid.{uuid4()}",
            "timestamp": str(int(time.time()) - age),
            "type": "text",
            "text": {"body": text},
        }
        person = {"profile": {"name": "Tunde"}}
        if wa_id:
            message["from"] = person["wa_id"] = wa_id
        if user_id:
            message["from_user_id"] = person["user_id"] = user_id
        return hook({"messages": [message], "contacts": [person]}, **options)

    return send
