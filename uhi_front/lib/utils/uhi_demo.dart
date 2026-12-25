import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_storage.dart';

/// Answers like the Uhi server, with made-up people and messages, so the app
/// and the offline AI can be tried before there is a server or a WhatsApp
/// number. Nothing leaves the phone. The numbers belong to nobody: they are in
/// the +1 555 0100 range kept for fiction.
class UhiDemo {
  static Map<String, dynamic>? _state;

  static Map<String, dynamic> _message (String id, String direction, String text, DateTime at, {Map? attachment}) {
    return {
      "id": id,
      "direction": direction,
      "source": direction == "in" ? "client" : "app",
      "type": attachment == null ? "text" : "document",
      "text": text,
      "attachment": attachment,
      "status": direction == "in" ? "received" : "read",
      "sent_at": at.toUtc().toIso8601String(),
    };
  }

  static Map<String, dynamic> _start () {
    final now = DateTime.now();
    DateTime ago (int minutes) => now.subtract(Duration(minutes: minutes));

    final messages = {
      "demo1": [
        _message("m1", "in", "Good morning. I got your number from my sister Bola, you handled her tenancy matter.", ago(95)),
        _message("m2", "in", "My landlord gave me a quit notice on Monday. He says I must leave in 7 days but my rent is paid until 31 March.", ago(93)),
        _message("m3", "in", "He has also sold the generator we all paid for. Can he do this? How much do you charge?", ago(92)),
        _message("m4", "in", "Please I need to know before Friday", ago(12)),
      ],
      "demo2": [
        _message("m5", "in", "Hello, the supplier has sent back the agreement with changes.", ago(1500)),
        _message("m6", "out", "Thank you. Please send me their version and I will compare it with ours.", ago(1480)),
        _message("m7", "in", "Here it is. They want payment in 14 days instead of 30 and they removed the late delivery penalty.", ago(170), attachment: {"mime_type": "application/pdf", "filename": "Supply agreement v3.pdf"}),
        _message("m8", "in", "Our board meets on Thursday at 10, I would like to have your comments by Wednesday evening.", ago(168)),
      ],
      "demo3": [
        _message("m9", "in", "Is the affidavit ready to sign?", ago(3000)),
        _message("m10", "out", "Yes. You can come to the office tomorrow from 10:00 with a valid ID.", ago(2950)),
        _message("m11", "in", "I will be there, thank you", ago(2940)),
        _message("m12", "out", "You are welcome. See you tomorrow.", ago(2935)),
      ],
      "demo4": <Map<String, dynamic>>[],
    };

    Map<String, dynamic> chat (String id, String name, String phone, String kind, String? waitingOn) {
      final last = messages[id]!.lastOrNull;
      return {
        "id": id,
        "name": name,
        "phone": phone,
        "kind": kind,
        "waiting_on": waitingOn,
        "last_message": last?["text"],
        "last_message_at": last?["sent_at"],
      };
    }

    return {
      "me": {
        "id": "demo",
        "name": "Sample Lawyer",
        "email": "sample@example.com",
        "country": "NG",
        "practice_area": "General practice",
        "enrolment_number": "SAMPLE",
        "directory_consent": false,
        "allow_paid_messages": false,
        "office": {
          "timezone": "Africa/Lagos",
          "days": {
            for (final day in ["mon", "tue", "wed", "thu", "fri"]) day: {"open": "09:00", "close": "17:00"},
            "sat": null,
            "sun": null,
          },
          "notice_enabled": true,
          "notice": "Thank you for your message. The office is closed now and will reply when it opens.",
        },
        "number": null,
      },
      "chats": [
        chat("demo1", "Tunde A.", "+15550100101", "new", "lawyer"),
        chat("demo2", "Ngozi, Brightway Foods", "+15550100102", "client", "lawyer"),
        chat("demo3", "Mr. Ibrahim", "+15550100103", "client", "client"),
        chat("demo4", "Cousin Emeka", "+15550100104", "ignored", null),
      ],
      "messages": messages,
      "sent": 1,
    };
  }

  static Future<void> reset () async {
    _state = _start();
    await UhiStorage.writeCache("demo", _state);
  }

  static Map<String, dynamic> _find (String id) {
    return (_state!["chats"] as List).firstWhere(
      (chat) => chat["id"] == id,
      orElse: () => throw UhiException("CHAT_NOT_FOUND", "Chat was not found."),
    );
  }

  static Future<Map<String, dynamic>> answer (String method, String path, Map<String, dynamic>? body) async {
    if (_state == null) {
      final saved = await UhiStorage.readCache("demo");
      saved is Map<String, dynamic> ? _state = saved : await reset();
    }
    final uri = Uri.parse(path);
    final data = await _answer(method, uri.pathSegments.skip(1).toList(), uri.queryParameters, body ?? {});
    if (method != "GET") await UhiStorage.writeCache("demo", _state);
    return data;
  }

  static Future<Map<String, dynamic>> _answer (String method, List<String> parts, Map<String, String> query, Map<String, dynamic> body) async {
    final me = _state!["me"] as Map;
    final chats = _state!["chats"] as List;

    if (parts.first == "me") {
      if (method == "DELETE") return {"data": {}};
      if (parts.length == 1) {
        me.addAll(body);
        return {"data": me};
      }
      if (parts[1] == "usage") {
        final now = DateTime.now();
        return {
          "data": {
            "month": "${now.year}-${now.month.toString().padLeft(2, "0")}",
            "chats": 2,
            "messages_sent": _state!["sent"],
            "free_messages": 1000,
            "allow_paid_messages": me["allow_paid_messages"],
          }
        };
      }
      me[parts[1]] = parts[1] == "number" ? {...body, "connected": false} : body;
      return {"data": me[parts[1]]};
    }

    if (parts.first == "chats" && parts.length == 1) {
      if (method == "POST") {
        final phone = "+${body["phone"].toString().replaceAll(RegExp(r"\D"), "")}";
        if (!RegExp(r"^\+[1-9]\d{7,14}$").hasMatch(phone)) {
          throw UhiException("VALIDATION_ERROR", "Give a full phone number and a kind.");
        }
        if (chats.any((chat) => chat["phone"] == phone)) {
          throw UhiException("CONTACT_EXISTS", "This person is already in Uhi.");
        }
        final chat = <String, dynamic>{
          "id": "demo${chats.length + 1}",
          "name": body["name"],
          "phone": phone,
          "kind": body["kind"],
          "waiting_on": null,
          "last_message": null,
          "last_message_at": null,
        };
        chats.add(chat);
        (_state!["messages"] as Map)[chat["id"]] = <Map<String, dynamic>>[];
        return {"data": chat};
      }
      final kind = query["kind"];
      return {"data": [for (final chat in chats) if (kind == null ? chat["kind"] != "ignored" : chat["kind"] == kind) chat]};
    }

    if (parts.first == "chats") {
      final chat = _find(parts[1]);
      if (parts.length == 2) {
        chat.addAll(body);
        return {"data": chat};
      }
      final messages = (_state!["messages"] as Map)[chat["id"]] as List;
      if (method == "GET") {
        return {"data": messages, "meta": {"has_more": false, "can_reply": messages.isNotEmpty}};
      }
      final message = _message("sent${DateTime.now().microsecondsSinceEpoch}", "out", body["text"], DateTime.now());
      message["status"] = "sent";
      messages.add(message);
      chat.addAll({"waiting_on": "client", "last_message": message["text"], "last_message_at": message["sent_at"]});
      _state!["sent"]++;
      return {"data": message};
    }

    return {"data": {}};
  }
}
