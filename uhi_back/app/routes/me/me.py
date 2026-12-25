import re

from flask import current_app, g
from flask_restful import Resource
from werkzeug.security import check_password_hash

from app.extensions import mongo
from app.routes.common import clean_text, data_response, error_response, request_object
from app.services.auth import login_required
from app.services.numbers import choose, number_data
from app.services.office import validate_office
from app.services.usage import usage_data

PHONE = re.compile(r"^\+[1-9]\d{7,14}$")
LAWYER_DATA = (
    "messages",
    "contacts",
    "inbound",
    "numbers",
    "usage",
    "usage_chats",
    "sessions",
)


def lawyer_data(lawyer):
    return {
        "id": str(lawyer["_id"]),
        **{
            field: lawyer[field]
            for field in (
                "name",
                "email",
                "country",
                "practice_area",
                "enrolment_number",
                "directory_consent",
                "allow_paid_messages",
                "office",
            )
        },
        "number": number_data(mongo.numbers.find_one({"lawyer_id": lawyer["_id"]})),
    }


class Me(Resource):
    @login_required
    def get(self):
        return data_response(lawyer_data(g.lawyer))

    @login_required
    def patch(self):
        data, changes, errors = request_object(), {}, {}
        for field, limit in (("name", 120), ("practice_area", 120), ("enrolment_number", 60)):
            if field in data:
                changes[field] = clean_text(data[field], limit)
                if not changes[field]:
                    errors[field] = "This is required."
        for field in ("directory_consent", "allow_paid_messages"):
            if field in data:
                changes[field] = data[field]
                if not isinstance(data[field], bool):
                    errors[field] = "Use true or false."
        if errors or not changes:
            return error_response("VALIDATION_ERROR", "Check the details.", 422, errors)
        mongo.lawyers.update_one({"_id": g.lawyer["_id"]}, {"$set": changes})
        return data_response(lawyer_data({**g.lawyer, **changes}))

    @login_required
    def delete(self):
        password = request_object().get("password")
        if (
            not isinstance(password, str)
            or len(password) > 128
            or not check_password_hash(g.lawyer["password_hash"], password)
        ):
            return error_response("INVALID_PASSWORD", "The password is wrong.", 403)
        # Disconnect first, so no new message can arrive while the rest is deleted.
        mongo.numbers.delete_one({"lawyer_id": g.lawyer["_id"]})
        for name in LAWYER_DATA:
            mongo.db[name].delete_many({"lawyer_id": g.lawyer["_id"]})
        mongo.lawyers.delete_one({"_id": g.lawyer["_id"]})
        return data_response({"message": "The account and its data are deleted."})


class Office(Resource):
    @login_required
    def put(self):
        office, errors = validate_office(request_object())
        if errors:
            return error_response("VALIDATION_ERROR", "Check the office hours.", 422, errors)
        mongo.lawyers.update_one({"_id": g.lawyer["_id"]}, {"$set": {"office": office}})
        return data_response(office)


class Number(Resource):
    @login_required
    def put(self):
        data = request_object()
        phone = data.get("phone")
        phone = re.sub(r"[\s()-]", "", phone) if isinstance(phone, str) else ""
        errors = {}
        if data.get("mode") not in ("new", "existing"):
            errors["mode"] = "Choose new or existing."
        if not PHONE.match(phone):
            errors["phone"] = "Use the full number with the country code, such as +234..."
        if errors:
            return error_response("VALIDATION_ERROR", "Check the number.", 422, errors)
        return data_response(number_data(choose(g.lawyer["_id"], data["mode"], phone)))


class Usage(Resource):
    @login_required
    def get(self):
        return data_response(usage_data(g.lawyer, current_app.config["FREE_MESSAGES_PER_MONTH"]))


def register_routes(api):
    api.add_resource(Me, "/api/me")
    api.add_resource(Office, "/api/me/office")
    api.add_resource(Number, "/api/me/number")
    api.add_resource(Usage, "/api/me/usage")
