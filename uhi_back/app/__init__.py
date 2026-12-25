from flask import Flask

from app.config import load_config
from app.extensions import JWTCompatibleApi, jwt, mongo


def create_app(config_overrides=None):
    app = Flask(__name__)
    load_config(app, config_overrides)
    mongo.init_app(app)
    jwt.init_app(app)

    from app.cli import register_commands
    from app.http import configure_http
    from app.routes import register_routes

    api = JWTCompatibleApi()
    register_routes(api)
    api.init_app(app)
    configure_http(app)
    register_commands(app)
    return app
