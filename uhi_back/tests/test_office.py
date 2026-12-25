from datetime import datetime, timezone

import pytest

from app.services.office import DEFAULT_OFFICE, office_state


def at(text):
    return datetime.fromisoformat(text).replace(tzinfo=timezone.utc)


# Lagos is one hour ahead of UTC. 25 December 2026 is a Friday.
@pytest.mark.parametrize(
    "moment, is_open, opens",
    [
        ("2026-12-25T07:59", False, "2026-12-25T09:00:00+01:00"),
        ("2026-12-25T08:00", True, None),
        ("2026-12-25T15:59", True, None),
        ("2026-12-25T16:00", False, "2026-12-28T09:00:00+01:00"),
        ("2026-12-27T12:00", False, "2026-12-28T09:00:00+01:00"),
    ],
)
def test_default_hours(moment, is_open, opens):
    state, opening = office_state(DEFAULT_OFFICE, at(moment))
    assert state is is_open
    assert (opening.isoformat() if opening else None) == opens


def test_office_that_never_opens():
    office = {**DEFAULT_OFFICE, "days": dict.fromkeys(DEFAULT_OFFICE["days"])}
    assert office_state(office, at("2026-12-25T12:00")) == (False, None)


def test_one_day_office_closed_after_hours_opens_next_week():
    days = {**dict.fromkeys(DEFAULT_OFFICE["days"]), "fri": {"open": "09:00", "close": "17:00"}}
    _, opening = office_state({**DEFAULT_OFFICE, "days": days}, at("2026-12-25T20:00"))
    assert opening.date().isoformat() == "2027-01-01"


@pytest.mark.parametrize(
    "change",
    [
        {"timezone": "Mars/Base"},
        {"days": {"mon": None}},
        {"days": {**DEFAULT_OFFICE["days"], "mon": {"open": "17:00", "close": "09:00"}}},
        {"days": {**DEFAULT_OFFICE["days"], "mon": {"open": "9am", "close": "5pm"}}},
        {"notice": ""},
        {"notice_enabled": "yes"},
    ],
)
def test_bad_office_hours_are_refused(lawyer, change):
    assert lawyer.call("PUT", "/api/me/office", **{**DEFAULT_OFFICE, **change}).status_code == 422
