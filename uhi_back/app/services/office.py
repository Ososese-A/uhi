"""Opening and closing times, always worked out in the lawyer's own time zone."""

import re
from datetime import datetime, time, timedelta
from zoneinfo import ZoneInfo, available_timezones

DAYS = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
CLOCK = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")
DEFAULT_OFFICE = {
    "timezone": "Africa/Lagos",
    "days": {
        **{day: {"open": "09:00", "close": "17:00"} for day in DAYS[:5]},
        "sat": None,
        "sun": None,
    },
    "notice_enabled": True,
    "notice": "Thank you for your message. The office is closed now and will reply when it opens.",
}


def validate_office(data):
    """Return (office, errors)."""
    errors = {}
    if data.get("timezone") not in available_timezones():
        errors["timezone"] = "Choose a valid time zone, such as Africa/Lagos."
    days = data.get("days")
    clean_days = {}
    if not isinstance(days, dict) or set(days) != set(DAYS):
        errors["days"] = "Give all seven days, with null for a closed day."
    else:
        for day, hours in days.items():
            if hours is None:
                clean_days[day] = None
                continue
            opens = hours.get("open") if isinstance(hours, dict) else None
            closes = hours.get("close") if isinstance(hours, dict) else None
            if not all(isinstance(v, str) and CLOCK.match(v) for v in (opens, closes)):
                errors["days"] = "Write times as 09:00."
            elif opens >= closes:
                errors["days"] = "Closing time must be after opening time."
            else:
                clean_days[day] = {"open": opens, "close": closes}
    notice = data.get("notice")
    if not isinstance(notice, str) or not 1 <= len(notice.strip()) <= 1000:
        errors["notice"] = "Write a notice of up to 1,000 characters."
    if not isinstance(data.get("notice_enabled"), bool):
        errors["notice_enabled"] = "Use true or false."
    if errors:
        return None, errors
    return {
        "timezone": data["timezone"],
        "days": clean_days,
        "notice_enabled": data["notice_enabled"],
        "notice": notice.strip(),
    }, {}


def _at(day, clock, zone):
    hour, minute = clock.split(":")
    return datetime.combine(day, time(int(hour), int(minute)), zone)


def office_state(office, now):
    """Return (is_open, next_opening). next_opening is None when open or never open."""
    zone = ZoneInfo(office["timezone"])
    local = now.astimezone(zone)
    for ahead in range(8):
        day = local.date() + timedelta(days=ahead)
        hours = office["days"][DAYS[day.weekday()]]
        if not hours:
            continue
        opens, closes = _at(day, hours["open"], zone), _at(day, hours["close"], zone)
        if opens <= now < closes:
            return True, None
        if now < opens:
            return False, opens
    return False, None
