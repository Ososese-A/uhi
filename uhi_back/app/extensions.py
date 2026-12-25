from flask import current_app
from flask_jwt_extended import JWTManager
from flask_restful import Api
from pymongo import ASCENDING, DESCENDING, MongoClient


class JWTCompatibleApi(Api):
    """Let Flask's own handlers format every error the same way."""

    def error_router(self, original_handler, error):
        return original_handler(error)


class Mongo:
    def init_app(self, app):
        app.extensions["mongo"] = MongoClient(
            app.config["MONGO_URI"],
            tz_aware=True,
            serverSelectionTimeoutMS=5000,
            connect=False,
        )

    @property
    def client(self):
        return current_app.extensions["mongo"]

    @property
    def db(self):
        return self.client[current_app.config["MONGO_DB_NAME"]]

    def __getattr__(self, name):
        if name.startswith("_"):
            raise AttributeError(name)
        return self.db[name]

    def create_indexes(self):
        self.lawyers.create_index("email", unique=True)
        self.sessions.create_index("lawyer_id")
        self.sessions.create_index("expires_at", expireAfterSeconds=0)
        self.rate_limits.create_index("expires_at", expireAfterSeconds=0)
        self.numbers.create_index("lawyer_id", unique=True)
        self.numbers.create_index(
            "phone_number_id",
            unique=True,
            partialFilterExpression={"phone_number_id": {"$type": "string"}},
        )
        # WhatsApp may give a phone number, a user id or both for the same person.
        for field in ("wa_id", "user_id"):
            self.contacts.create_index(
                [("lawyer_id", ASCENDING), (field, ASCENDING)],
                unique=True,
                partialFilterExpression={field: {"$type": "string"}},
            )
        self.contacts.create_index([("lawyer_id", ASCENDING), ("last_message_at", DESCENDING)])
        self.messages.create_index(
            [("lawyer_id", ASCENDING), ("wa_message_id", ASCENDING)],
            unique=True,
            partialFilterExpression={"wa_message_id": {"$type": "string"}},
        )
        self.messages.create_index(
            [("lawyer_id", ASCENDING), ("client_ref", ASCENDING)],
            unique=True,
            partialFilterExpression={"client_ref": {"$type": "string"}},
        )
        self.messages.create_index(
            [("contact_id", ASCENDING), ("sent_at", DESCENDING), ("_id", DESCENDING)]
        )
        self.inbound.create_index("key", unique=True)
        self.inbound.create_index("next_attempt_at")
        self.usage.create_index([("lawyer_id", ASCENDING), ("month", ASCENDING)], unique=True)
        self.usage_chats.create_index(
            [("lawyer_id", ASCENDING), ("month", ASCENDING), ("contact_id", ASCENDING)],
            unique=True,
        )


mongo = Mongo()
jwt = JWTManager()
