/// Dates and office hours, worded the way the screens show them.
class UhiTime {
  static const List<String> days = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];
  static const Map<String, String> dayNames = {
    "mon": "Monday",
    "tue": "Tuesday",
    "wed": "Wednesday",
    "thu": "Thursday",
    "fri": "Friday",
    "sat": "Saturday",
    "sun": "Sunday",
  };
  static const List<String> _months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

  static String clock (DateTime time) {
    return "${time.hour.toString().padLeft(2, "0")}:${time.minute.toString().padLeft(2, "0")}";
  }

  static String _date (DateTime time) => "${time.day} ${_months[time.month - 1]}";

  /// "14:05" today, "Yesterday", or "3 Dec".
  static String short (String? iso, {DateTime? now}) {
    final time = DateTime.tryParse(iso ?? "")?.toLocal();
    if (time == null) return "";
    final today = now ?? DateTime.now();
    if (_isSameDay(time, today)) return clock(time);
    if (_isSameDay(time, DateTime(today.year, today.month, today.day - 1))) return "Yesterday";
    return _date(time);
  }

  /// The heading above a day's messages.
  static String day (String? iso, {DateTime? now}) {
    final time = DateTime.tryParse(iso ?? "")?.toLocal();
    if (time == null) return "";
    final today = now ?? DateTime.now();
    if (_isSameDay(time, today)) return "Today";
    final label = short(iso, now: today);
    if (label == "Yesterday") return label;
    return time.year == today.year ? label : "$label ${time.year}";
  }

  static bool _isSameDay (DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// "Open until 17:00" or "Closed. Opens Monday 09:00". [now] is the time in
  /// the office's own zone.
  static String officeLine (Map office, DateTime now) {
    final hours = office["days"] as Map;
    final time = clock(now);
    for (var ahead = 0; ahead < 8; ahead++) {
      final day = days[(now.weekday - 1 + ahead) % 7];
      final today = hours[day];
      if (today == null) continue;
      if (ahead == 0) {
        if (time.compareTo(today["close"]) >= 0) continue;
        if (time.compareTo(today["open"]) >= 0) return "Open until ${today["close"]}";
        return "Closed. Opens at ${today["open"]}";
      }
      return "Closed. Opens ${ahead == 1 ? "tomorrow" : dayNames[day]} at ${today["open"]}";
    }
    return "Closed";
  }
}
