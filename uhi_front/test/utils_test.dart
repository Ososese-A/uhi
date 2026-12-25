import 'package:flutter_test/flutter_test.dart';
import 'package:uhi/utils/uhi_ai.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_time.dart';

Map<String, dynamic> message (String id, String text, {String direction = "in", Map? attachment}) {
  return {"id": id, "direction": direction, "type": "text", "text": text, "attachment": attachment, "sent_at": "2026-01-05T10:00:00+00:00"};
}

void main() {
  final office = {
    "timezone": "Africa/Lagos",
    "days": {
      for (final day in UhiTime.days.take(5)) day: {"open": "09:00", "close": "17:00"},
      "sat": null,
      "sun": null,
    }
  };

  test("the office line says when it opens next", () {
    expect(UhiTime.officeLine(office, DateTime(2026, 1, 5, 8, 30)), "Closed. Opens at 09:00");
    expect(UhiTime.officeLine(office, DateTime(2026, 1, 5, 9)), "Open until 17:00");
    expect(UhiTime.officeLine(office, DateTime(2026, 1, 5, 17)), "Closed. Opens tomorrow at 09:00");
    expect(UhiTime.officeLine(office, DateTime(2026, 1, 9, 18)), "Closed. Opens Monday at 09:00");
    expect(UhiTime.officeLine({"days": {}}, DateTime(2026, 1, 5)), "Closed");
    // Open one day a week, just after closing.
    final mondays = {"days": {"mon": {"open": "09:00", "close": "12:00"}}};
    expect(UhiTime.officeLine(mondays, DateTime(2026, 1, 5, 13)), "Closed. Opens Monday at 09:00");
  });

  test("new messages join the older ones on screen without repeats or gaps", () {
    List<String> ids (List<Map<String, dynamic>> list) => [for (final item in list) item["id"]];
    final shown = [message("1", "a"), message("2", "b"), message("3", "c")];
    expect(ids(UhiChats.join(shown, [message("2", "b"), message("3", "c"), message("4", "d")])), ["1", "2", "3", "4"]);
    expect(ids(UhiChats.join(shown, [message("8", "x"), message("9", "y")])), ["8", "9"]);
    expect(ids(UhiChats.join([], shown)), ["1", "2", "3"]);
  });

  test("the AI reads the newest messages that fit, oldest first", () {
    final text = UhiAi.conversation([
      message("1", "old " * 1500),
      message("2", "Please review this", attachment: {"filename": "lease.pdf"}),
      message("3", "I will", direction: "out"),
    ]);
    expect(text, startsWith("Client ("));
    expect(text, contains("[sent a file: lease.pdf] Please review this"));
    expect(text, endsWith("I will"));
    expect(text, isNot(contains("old old")));
    expect(UhiAi.conversation([message("1", "x" * 9000)]).length, 6000);
  });

  test("the reply prompt carries the lawyer's own notes", () {
    final chat = [message("1", "Can he do this?")];
    expect(UhiAi.replyPrompt(chat, notes: "come on Monday"), contains("notes for the next message: come on Monday"));
    expect(UhiAi.replyPrompt(chat), isNot(contains("notes for the next message")));
  });

  test("numbers the AI leaves out of the lawyer's notes are found", () {
    const notes = "consultation 20k, tuesday 11am";
    expect(UhiAi.missingNumbers(notes, "Please come on Tuesday at 11:00. The fee is 20,000."), isEmpty);
    expect(UhiAi.missingNumbers(notes, "Please come on Tuesday at 11 am."), ["20000"]);
    expect(UhiAi.missingNumbers("ask for 21 days", "Please ask for 14 days."), ["21"]);
  });

  test("AI text is cleaned of wrappers and markdown", () {
    expect(UhiAi.cleanReply("Here is a draft reply:\n\"Good morning.\""), "Good morning.");
    expect(UhiAi.cleanReply("**Wants:** help\n* Rent is paid"), "Wants: help\n- Rent is paid");
    expect(UhiAi.cleanReply("Good morning. Here is what I need: your lease."), "Good morning. Here is what I need: your lease.");
  });

  test("both models are pinned to one exact version of their file", () {
    expect(UhiAi.models.keys, ["small", "large"]);
    for (final model in UhiAi.models.values) {
      expect(model["url"], matches(RegExp(r"^https://huggingface\.co/.+/resolve/[0-9a-f]{40}/")));
      expect(model["url"], endsWith("/${model["file"]}"));
      expect(model["file"], contains("abliterated"));
    }
  });
}
