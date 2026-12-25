import re

from flask import current_app
from flask_jwt_extended import get_jwt, jwt_required
from flask_restful import Resource
from pymongo.errors import DuplicateKeyError
from werkzeug.security import check_password_hash, generate_password_hash

from app.extensions import mongo
from app.routes.common import clean_text, data_response, error_response, request_object
from app.services.auth import end_session, refresh_session, start_session, utcnow
from app.services.office import DEFAULT_OFFICE

EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


class Register(Resource):
    def post(self):
        data = request_object()
        email = clean_text(data.get("email"), 254)
        password = data.get("password")
        details = {
            "name": clean_text(data.get("name"), 120),
            "country": clean_text(data.get("country"), 2),
            "practice_area": clean_text(data.get("practice_area"), 120),
            "enrolment_number": clean_text(data.get("enrolment_number"), 60),
        }
        errors = {field: "This is required." for field, value in details.items() if not value}
        if details["country"] and not re.fullmatch(r"[A-Za-z]{2}", details["country"]):
            errors["country"] = "Use a two-letter country code, such as NG."
        if not email or not EMAIL.match(email):
            errors["email"] = "Enter a valid email address."
        if not isinstance(password, str) or not 10 <= len(password) <= 128:
            errors["password"] = "Use 10 to 128 characters."
        if errors:
            return error_response("VALIDATION_ERROR", "Check the details.", 422, errors)
        lawyer = {
            **details,
            "country": details["country"].upper(),
            "email": email.lower(),
            "password_hash": generate_password_hash(password),
            "office": DEFAULT_OFFICE,
            # Lawyers are never listed unless they choose to be.
            "directory_consent": False,
            "allow_paid_messages": False,
            "created_at": utcnow(),
        }
        try:
            mongo.lawyers.insert_one(lawyer)
        except DuplicateKeyError:
            return error_response("EMAIL_TAKEN", "This email already has an account.", 409)
        return data_response(start_session(lawyer["_id"]), 201)


class Login(Resource):
    def post(self):
        data = request_object()
        email, password = data.get("email"), data.get("password")
        if not isinstance(email, str) or not isinstance(password, str) or len(password) > 128:
            return error_response("INVALID_LOGIN", "The email or password is wrong.", 401)
        lawyer = mongo.lawyers.find_one({"email": email.strip().lower()})
        # The same work is done for unknown emails, so timing does not reveal them.
        known = (
            lawyer["password_hash"] if lawyer else current_app.config["AUTH_DUMMY_PASSWORD_HASH"]
        )
        if not check_password_hash(known, password) or not lawyer:
            return error_response("INVALID_LOGIN", "The email or password is wrong.", 401)
        return data_response(start_session(lawyer["_id"]))


class Refresh(Resource):
    @jwt_required(refresh=True)
    def post(self):
        tokens = refresh_session()
        if not tokens:
            return error_response("SESSION_REVOKED", "Sign in again.", 401)
        return data_response(tokens)


class Logout(Resource):
    @jwt_required()
    def post(self):
        end_session(get_jwt()["sid"])
        return data_response({"message": "Signed out."})


def register_routes(api):
    api.add_resource(Register, "/api/auth/register")
    api.add_resource(Login, "/api/auth/login")
    api.add_resource(Refresh, "/api/auth/refresh")
    api.add_resource(Logout, "/api/auth/logout")
