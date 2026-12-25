from datetime import timedelta

from app.extensions import mongo
from app.services.auth import utcnow


def test_signup_hides_the_password_and_does_not_list_the_lawyer(lawyer):
    data = lawyer.call("GET", "/api/me").json["data"]
    assert data["country"] == "NG" and data["directory_consent"] is False
    assert "password_hash" not in data


def test_signup_reports_every_problem(client):
    response = client.post("/api/auth/register", json={"email": "nope", "password": "short"})
    assert response.status_code == 422
    assert {"email", "password", "name", "enrolment_number"} <= set(
        response.json["error"]["fields"]
    )


def test_login_is_the_same_for_unknown_email_and_wrong_password(client, lawyer):
    answers = [
        client.post("/api/auth/login", json={"email": email, "password": "wrong-password"})
        for email in ("ada@example.com", "nobody@example.com")
    ]
    assert [row.status_code for row in answers] == [401, 401]
    assert answers[0].json["error"]["message"] == answers[1].json["error"]["message"]


def test_reusing_an_old_refresh_token_ends_the_session(client, lawyer):
    old = {"Authorization": f"Bearer {lawyer.tokens['refresh_token']}"}
    fresh = client.post("/api/auth/refresh", headers=old)
    assert fresh.status_code == 200
    # Right away it still works, in case the phone never got the answer.
    assert client.post("/api/auth/refresh", headers=old).status_code == 200
    mongo.sessions.update_many({}, {"$set": {"refreshed_at": utcnow() - timedelta(minutes=3)}})
    assert client.post("/api/auth/refresh", headers=old).status_code == 401
    new = {"Authorization": f"Bearer {fresh.json['data']['access_token']}"}
    assert client.get("/api/me", headers=new).status_code == 401


def test_logout_stops_the_access_token(lawyer):
    assert lawyer.call("POST", "/api/auth/logout").status_code == 200
    assert lawyer.call("GET", "/api/me").status_code == 401


def test_too_many_logins_are_slowed(app, client, lawyer):
    app.config["RATE_LIMIT_ENABLED"] = True
    body = {"email": "ada@example.com", "password": "wrong-password"}
    codes = [client.post("/api/auth/login", json=body).status_code for _ in range(11)]
    assert codes[:10] == [401] * 10 and codes[10] == 429


def test_deleting_an_account_removes_only_that_lawyers_data(lawyer, other, write, sent):
    write()
    write(number_id="2000")
    assert lawyer.call("DELETE", "/api/me", password="wrong").status_code == 403
    assert lawyer.call("DELETE", "/api/me", password="a-good-password").status_code == 200
    for name in ("lawyers", "messages", "contacts", "numbers", "usage_chats", "sessions"):
        assert mongo.db[name].count_documents({}) == 1, name
    assert len(other.chats()) == 1
