import time

import pytest
from pymongo.errors import AutoReconnect

from app.extensions import mongo
from app.services import inbox, whatsapp
from tests.conftest import CLIENT

OPEN = {"open": "00:00", "close": "23:59"}


def messages(lawyer, chat):
    return lawyer.call("GET", f"/api/chats/{chat['id']}/messages").json


def reply(lawyer, chat, text="Noted.", ref="r1"):
    return lawyer.call("POST", f"/api/chats/{chat['id']}/messages", text=text, client_ref=ref)


def make_due():
    mongo.inbound.update_many({}, {"$set": {"next_attempt_at": inbox.utcnow()}})


def test_webhook_checks(client, lawyer):
    path = "/api/webhooks/whatsapp"
    query = {"hub.mode": "subscribe", "hub.verify_token": "verify-me", "hub.challenge": "42"}
    assert client.get(path, query_string=query).text == "42"
    assert client.get(path, query_string={**query, "hub.verify_token": "x"}).status_code == 403
    assert client.post(path, json={}).status_code == 401
    bad = {"X-Hub-Signature-256": "sha256=é"}
    assert client.post(path, json={}, headers=bad).status_code == 401


def test_message_appears_once_and_is_encrypted(lawyer, write, sent):
    lawyer.hours(OPEN)
    write("Secret deed", message_id="wamid.1")
    write("Secret deed", message_id="wamid.1")
    [chat] = lawyer.chats()
    assert (chat["name"], chat["kind"], chat["waiting_on"]) == ("Tunde", "new", "lawyer")
    assert [row["text"] for row in messages(lawyer, chat)["data"]] == ["Secret deed"]
    assert "Secret deed" not in str(list(mongo.messages.find())) + str(list(mongo.contacts.find()))


def test_message_survives_a_failure_and_is_processed_later(lawyer, write, sent, monkeypatch):
    lawyer.hours(OPEN)
    with monkeypatch.context() as patch:
        patch.setattr(inbox, "save_contact", lambda *a: 1 / 0)
        write("Do not lose me")
    assert lawyer.chats() == [] and mongo.inbound.count_documents({}) == 1
    assert "Do not lose me" not in str(list(mongo.inbound.find()))
    make_due()
    assert inbox.process_waiting() == 1
    assert lawyer.chats()[0]["last_message"] == "Do not lose me"
    assert mongo.inbound.count_documents({}) == 0


def test_ignored_people_are_never_saved(lawyer, write, sent):
    assert lawyer.call("POST", "/api/chats", phone=f"+{CLIENT}", kind="ignored").status_code == 201
    assert write("Private", process=False).json["data"]["saved"] == 0
    assert mongo.inbound.count_documents({}) == mongo.messages.count_documents({}) == 0
    assert lawyer.chats() == [] and len(lawyer.chats("?kind=ignored")) == 1
    assert sent == []


def test_ignored_while_a_message_is_waiting(lawyer, write, sent):
    write("First")
    write("Second", process=False)
    chat = lawyer.chats()[0]
    lawyer.call("PATCH", f"/api/chats/{chat['id']}", kind="ignored")
    inbox.process_waiting()
    assert mongo.messages.count_documents({"direction": "in"}) == 1


def test_phone_number_and_user_id_become_one_person(lawyer, write, sent):
    lawyer.hours(OPEN)
    write("By phone")
    write("By user id", wa_id=None, user_id="NG.1")
    assert len(lawyer.chats()) == 2
    write("Both", user_id="NG.1")
    [chat] = lawyer.chats()
    assert len(messages(lawyer, chat)["data"]) == 3


def test_closed_notice_is_sent_once_per_closed_period(lawyer, write, sent):
    lawyer.hours(None)
    write("Hello")
    write("Are you there?")
    assert sent == [(CLIENT, "We are closed.")]
    assert lawyer.chats()[0]["waiting_on"] == "lawyer"


def test_no_notice_when_open_or_for_old_messages(lawyer, write, sent):
    lawyer.hours(OPEN)
    write()
    lawyer.hours(None)
    write(age=7200)
    assert sent == []


def test_reply_is_sent_once_even_if_the_app_retries(lawyer, write, sent):
    lawyer.hours(OPEN)
    write()
    [chat] = lawyer.chats()
    first, second = reply(lawyer, chat), reply(lawyer, chat)
    assert (first.status_code, second.status_code) == (201, 200)
    assert first.json["data"]["id"] == second.json["data"]["id"]
    assert sent == [(CLIENT, "Noted.")]
    assert lawyer.chats()[0]["waiting_on"] == "client"


def test_reply_after_24_hours_is_refused(lawyer, write, sent):
    write(age=90000)
    [chat] = lawyer.chats()
    assert messages(lawyer, chat)["meta"]["can_reply"] is False
    assert reply(lawyer, chat).json["error"]["code"] == "REPLY_WINDOW_CLOSED"
    assert sent == []


def test_unconnected_number_opens_whatsapp_instead(lawyer, write, sent):
    write()
    [chat] = lawyer.chats()
    lawyer.call("PUT", "/api/me/number", mode="existing", phone="+2348077777777")
    error = reply(lawyer, chat, "See you & Bola").json["error"]
    assert error["open_whatsapp"] == f"https://wa.me/{CLIENT}?text=See%20you%20%26%20Bola"


def test_sending_stops_at_the_limit_unless_paid_messages_are_allowed(app, lawyer, write, sent):
    app.config["FREE_MESSAGES_PER_MONTH"] = 1
    lawyer.hours(OPEN)
    write()
    [chat] = lawyer.chats()
    assert reply(lawyer, chat, ref="1").status_code == 201
    assert reply(lawyer, chat, ref="2").json["error"]["code"] == "MESSAGE_LIMIT_REACHED"
    lawyer.call("PATCH", "/api/me", allow_paid_messages=True)
    assert reply(lawyer, chat, ref="2").status_code == 201
    usage = lawyer.call("GET", "/api/me/usage").json["data"]
    assert (usage["chats"], usage["messages_sent"], len(sent)) == (1, 2, 2)


@pytest.mark.parametrize(
    "error, status, counted",
    [(whatsapp.SendRejected, "failed", 0), (whatsapp.SendUncertain, "uncertain", 1)],
)
def test_send_problems_are_shown(lawyer, write, monkeypatch, error, status, counted):
    lawyer.hours(OPEN)
    write()

    def fail(*_args):
        raise error()

    monkeypatch.setattr(whatsapp, "send_text", fail)
    [chat] = lawyer.chats()
    assert reply(lawyer, chat).json["data"]["status"] == status
    assert lawyer.call("GET", "/api/me/usage").json["data"]["messages_sent"] == counted


def test_receipts_never_go_backwards(lawyer, write, hook, sent):
    lawyer.hours(OPEN)
    write()
    [chat] = lawyer.chats()
    reply(lawyer, chat)
    for state in ("read", "delivered"):
        hook({"statuses": [{"id": "wamid.out1", "status": state}]})
    assert messages(lawyer, chat)["data"][-1]["status"] == "read"


def test_history_and_phone_messages_sync_without_charge_or_notice(lawyer, hook, sent):
    lawyer.hours(None)
    now = int(time.time())

    def old(message_id, sender, age):
        return {
            "id": message_id,
            "from": sender,
            "timestamp": str(now - age),
            "type": "text",
            "text": {"body": message_id},
        }

    thread = {"id": CLIENT, "messages": [old("a", CLIENT, 20), old("b", "2348099999999", 10)]}
    hook({"history": [{"threads": [thread]}]}, field="history")
    hook({"message_echoes": [{**old("c", "2348099999999", 0), "to": CLIENT}]}, "smb_message_echoes")
    [chat] = lawyer.chats()
    rows = messages(lawyer, chat)["data"]
    assert [(row["text"], row["direction"]) for row in rows] == [
        ("a", "in"),
        ("b", "out"),
        ("c", "out"),
    ]
    usage = lawyer.call("GET", "/api/me/usage").json["data"]
    assert sent == [] and usage["chats"] == usage["messages_sent"] == 0


def test_lawyers_cannot_reach_each_others_chats(lawyer, other, write, sent):
    write()
    [chat] = lawyer.chats()
    path = f"/api/chats/{chat['id']}"
    assert other.chats() == []
    assert other.call("GET", f"{path}/messages").status_code == 404
    assert other.call("PATCH", path, kind="client").status_code == 404
    assert reply(other, chat).status_code == 404


def test_long_chats_come_in_pages(lawyer, write, sent):
    lawyer.hours(OPEN)
    for index in range(53):
        write(str(index), age=100 - index)
    [chat] = lawyer.chats()
    newest = messages(lawyer, chat)
    path = f"/api/chats/{chat['id']}/messages?before={newest['data'][0]['id']}"
    older = lawyer.call("GET", path).json
    assert newest["meta"]["has_more"] is True and older["meta"]["has_more"] is False
    texts = [row["text"] for row in older["data"] + newest["data"]]
    assert texts == [str(index) for index in range(53)]


def test_unknown_numbers_are_dropped(lawyer, write):
    assert write(number_id="9999").json["data"]["saved"] == 0


class FakeResponse:
    def __init__(self, status_code, body=None):
        self.status_code, self.body = status_code, body

    def json(self):
        if self.body is None:
            raise ValueError
        return self.body


@pytest.mark.parametrize(
    "response, error",
    [
        (FakeResponse(400), whatsapp.SendRejected),
        (FakeResponse(503), whatsapp.SendUncertain),
        (FakeResponse(200), whatsapp.SendUncertain),
    ],
)
def test_whatsapp_answers_are_read_carefully(app, lawyer, monkeypatch, response, error):
    monkeypatch.setattr(whatsapp.requests, "post", lambda *a, **k: response)
    with pytest.raises(error):
        whatsapp.send_text(mongo.numbers.find_one(), {"wa_id": CLIENT}, "Hi")


def test_what_is_sent_to_whatsapp(app, lawyer, monkeypatch):
    seen = {}

    def post(url, **options):
        seen.update(options, url=url)
        return FakeResponse(200, {"messages": [{"id": "wamid.9"}]})

    monkeypatch.setattr(whatsapp.requests, "post", post)
    number = mongo.numbers.find_one()
    assert whatsapp.send_text(number, {"wa_id": CLIENT}, "Hi") == "wamid.9"
    assert seen["url"] == "https://graph.facebook.com/v26.0/1000/messages"
    assert seen["json"]["to"] == CLIENT and seen["headers"]["Authorization"] == "Bearer token"
    whatsapp.send_text(number, {"user_id": "NG.1"}, "Hi")
    assert seen["json"]["recipient"] == "NG.1" and "to" not in seen["json"]


def test_worker_keeps_going_when_the_database_is_away(app, monkeypatch):
    class Stop(Exception):
        pass

    results = iter([AutoReconnect(), 0])
    pauses = []

    def process():
        result = next(results)
        if isinstance(result, Exception):
            raise result
        return result

    def sleep(seconds):
        pauses.append(seconds)
        if len(pauses) == 2:
            raise Stop

    monkeypatch.setattr(inbox, "process_waiting", process)
    monkeypatch.setattr("app.cli.time.sleep", sleep)
    outcome = app.test_cli_runner().invoke(args=["run-worker"])
    assert isinstance(outcome.exception, Stop) and len(pauses) == 2
