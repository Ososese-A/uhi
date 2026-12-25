"""Request boundaries: proxy trust, CORS, safe errors and request ids."""

import logging
from uuid import uuid4

from flask import g, jsonify, request
from pymongo.errors import PyMongoError
from werkzeug.exceptions import HTTPException
from werkzeug.middleware.proxy_fix import ProxyFix

from app.services.rate_limits import enforce_auth_limits


def configure_http(app):
    app.logger.setLevel(logging.INFO)
    hops = app.config["PROXY_TRUSTED_HOPS"]
    if hops:
        app.wsgi_app = ProxyFix(app.wsgi_app, x_for=hops, x_proto=hops)

    @app.before_request
    def request_context():
        g.request_id = str(uuid4())
        if request.path.startswith("/api/webhooks/"):
            request.max_content_length = app.config["WEBHOOK_MAX_BYTES"]
        return enforce_auth_limits()

    @app.after_request
    def response_headers(response):
        response.headers["X-Request-ID"] = getattr(g, "request_id", "unknown")
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["Cache-Control"] = "no-store"
        response.vary.add("Origin")
        origin = request.headers.get("Origin")
        if origin in app.config["CORS_ORIGINS"]:
            response.headers["Access-Control-Allow-Origin"] = origin
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, PATCH, PUT, DELETE"
            response.headers["Access-Control-Allow-Headers"] = "Authorization, Content-Type"
        return response

    def failure(code, message, status):
        return jsonify(
            error={
                "code": code,
                "message": message,
                "request_id": getattr(g, "request_id", "unknown"),
            }
        ), status

    @app.errorhandler(HTTPException)
    def http_error(error):
        return failure(error.name.upper().replace(" ", "_"), error.name, error.code)

    # Only the kind of error is logged, because its text can contain client messages.
    @app.errorhandler(PyMongoError)
    def database_error(error):
        app.logger.error("database_failure id=%s kind=%s", g.request_id, type(error).__name__)
        return failure("SERVICE_UNAVAILABLE", "Try again later.", 503)

    @app.errorhandler(Exception)
    def unexpected(error):
        app.logger.error("request_failed id=%s kind=%s", g.request_id, type(error).__name__)
        return failure("INTERNAL_ERROR", "An unexpected error occurred.", 500)

    @app.get("/health/live")
    def live():
        return {"data": {"status": "ok"}}

    @app.get("/health/ready")
    def ready():
        from app.extensions import mongo

        mongo.db.command("ping")
        return {"data": {"status": "ok"}}
