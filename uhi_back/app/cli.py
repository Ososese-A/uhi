import time

import click
from cryptography.fernet import Fernet
from pymongo.errors import PyMongoError

from app.extensions import mongo
from app.services import inbox, numbers


def register_commands(app):
    @app.cli.command("create-indexes")
    def create_indexes():
        """Prepare the database. Safe to run again."""
        mongo.create_indexes()
        print("Database indexes are ready.")

    @app.cli.command("new-encryption-key")
    def new_encryption_key():
        """Print a new ENCRYPTION_KEY."""
        print(Fernet.generate_key().decode())

    @app.cli.command("link-number")
    @click.argument("email")
    @click.argument("phone_number_id")
    @click.option("--token", prompt="Meta access token", hide_input=True)
    def link_number(email, phone_number_id, token):
        """Connect a lawyer's chosen number to its Meta phone number id."""
        try:
            numbers.link(email, phone_number_id, token)
        except ValueError as error:
            raise click.ClickException(str(error)) from None
        print("The number is connected.")

    @app.cli.command("run-worker")
    @click.option("--once", is_flag=True, help="Process what is waiting, then stop.")
    def run_worker(once):
        """Retry WhatsApp messages that could not be processed on arrival."""
        while True:
            try:
                done = inbox.process_waiting()
            except PyMongoError as error:
                if once:
                    raise
                # The database is away for a moment. Messages wait there until it returns.
                app.logger.error("worker_paused kind=%s", type(error).__name__)
                done = 0
            if once:
                print(f"Processed {done} messages.")
                return
            if not done:
                time.sleep(5)
