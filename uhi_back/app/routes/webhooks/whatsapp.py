import hmac

from flask import Response, current_app, request
from flask_restful import Resource

from app.routes.common import data_response, error_response
from app.services import inbox
from app.services.whatsapp import signature_is_valid


class WhatsAppWebhook(Resource):
    def get(self):
        """Meta calls this once to confirm that the address belongs to Uhi."""
        expected = current_app.config["META_VERIFY_TOKEN"]
        given = request.args.get("hub.verify_token", "")
        if (
            not expected
            or request.args.get("hub.mode") != "subscribe"
            or not hmac.compare_digest(given.encode(), expected.encode())
        ):
            return error_response("FORBIDDEN", "Verification failed.", 403)
        return Response(request.args.get("hub.challenge", ""), mimetype="text/plain")

    def post(self):
        if not signature_is_valid(request.get_data(), request.headers.get("X-Hub-Signature-256")):
            return error_response("INVALID_SIGNATURE", "The signature is not valid.", 401)
        payload = request.get_json(silent=True)
        if not isinstance(payload, dict):
            return error_response("BAD_REQUEST", "Send a JSON object.", 400)
        # If saving fails, the error response makes Meta deliver it again later.
        return data_response({"saved": inbox.receive(payload)})


def register_routes(api):
    api.add_resource(WhatsAppWebhook, "/api/webhooks/whatsapp")
