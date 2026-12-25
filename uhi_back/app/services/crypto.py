"""Message text and access tokens are encrypted before they reach the database."""

from cryptography.fernet import Fernet
from flask import current_app


def encrypt(text):
    return Fernet(current_app.config["ENCRYPTION_KEY"]).encrypt(text.encode()).decode()


def decrypt(value):
    return Fernet(current_app.config["ENCRYPTION_KEY"]).decrypt(value.encode()).decode()
