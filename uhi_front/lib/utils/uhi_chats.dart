import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_storage.dart';

/// The lawyer's account and chats. Each answer from the server is also saved on
/// the phone, so the last chats can be read without a connection.
///
/// A chat is a plain Map:
/// {"id", "name", "phone", "kind": "new" | "client" | "ignored",
///  "waiting_on": "lawyer" | "client" | null, "last_message", "last_message_at"}
class UhiChats {
  /// Bumped after every change so open screens can reload.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static List<Map<String, dynamic>> _maps (dynamic list) {
    return [for (final item in (list as List? ?? [])) Map<String, dynamic>.from(item)];
  }

  // -------------------------------------------------------------- account --

  static Future<Map<String, dynamic>?> savedMe () async {
    final me = await UhiStorage.readCache("me");
    return me is Map ? Map<String, dynamic>.from(me) : null;
  }

  static Future<Map<String, dynamic>> _keepMe (Map me) async {
    await UhiStorage.writeCache("me", me);
    changes.value++;
    return Map<String, dynamic>.from(me);
  }

  static Future<Map<String, dynamic>> me () async {
    final data = (await UhiApi.call("GET", "/api/me"))["data"];
    await UhiStorage.writeCache("me", data);
    return Map<String, dynamic>.from(data);
  }

  static Future<Map<String, dynamic>> updateMe (Map<String, dynamic> fields) async {
    return _keepMe((await UhiApi.call("PATCH", "/api/me", fields))["data"]);
  }

  static Future<void> saveOffice (Map<String, dynamic> office) async {
    final saved = (await UhiApi.call("PUT", "/api/me/office", office))["data"];
    await _keepMe({...?await savedMe(), "office": saved});
  }

  static Future<void> saveNumber (String mode, String phone) async {
    final saved = (await UhiApi.call("PUT", "/api/me/number", {"mode": mode, "phone": phone}))["data"];
    await _keepMe({...?await savedMe(), "number": saved});
  }

  static Future<Map<String, dynamic>> usage () async {
    return Map<String, dynamic>.from((await UhiApi.call("GET", "/api/me/usage"))["data"]);
  }

  // ---------------------------------------------------------------- chats --

  static Future<List<Map<String, dynamic>>> savedChats () async => _maps(await UhiStorage.readCache("chats"));

  /// All chats, ignored people included.
  static Future<List<Map<String, dynamic>>> loadChats () async {
    final answers = await Future.wait([
      UhiApi.call("GET", "/api/chats"),
      UhiApi.call("GET", "/api/chats?kind=ignored"),
    ]);
    final chats = [for (final answer in answers) ..._maps(answer["data"])];
    await UhiStorage.writeCache("chats", chats);
    return chats;
  }

  static Future<Map<String, dynamic>> _keepChat (Map data) async {
    final chat = Map<String, dynamic>.from(data);
    final chats = await savedChats();
    final index = chats.indexWhere((item) => item["id"] == chat["id"]);
    index < 0 ? chats.insert(0, chat) : chats[index] = chat;
    await UhiStorage.writeCache("chats", chats);
    changes.value++;
    return chat;
  }

  static Future<Map<String, dynamic>> addPerson ({required String phone, required String name, required String kind}) async {
    final answer = await UhiApi.call("POST", "/api/chats", {
      "phone": phone,
      if (name.trim().isNotEmpty) "name": name.trim(),
      "kind": kind,
    });
    return _keepChat(answer["data"]);
  }

  static Future<Map<String, dynamic>> updateChat (String id, Map<String, dynamic> fields) async {
    return _keepChat((await UhiApi.call("PATCH", "/api/chats/$id", fields))["data"]);
  }

  static String nameOf (Map chat) => (chat["name"] ?? chat["phone"] ?? "Unknown person").toString();

  // ------------------------------------------------------------- messages --

  /// {"messages": [...], "has_more": bool, "can_reply": bool}, oldest first.
  static Future<Map<String, dynamic>?> savedMessages (String chatId) async {
    final saved = await UhiStorage.readCache("messages_$chatId");
    if (saved is! Map) return null;
    return {...Map<String, dynamic>.from(saved), "messages": _maps(saved["messages"])};
  }

  static Future<Map<String, dynamic>> loadMessages (String chatId, {String? before}) async {
    final answer = await UhiApi.call("GET", "/api/chats/$chatId/messages${before == null ? "" : "?before=$before"}");
    final page = {
      "messages": _maps(answer["data"]),
      "has_more": answer["meta"]["has_more"] == true,
      "can_reply": answer["meta"]["can_reply"] == true,
    };
    // Only the newest page is kept for reading offline.
    if (before == null) await UhiStorage.writeCache("messages_$chatId", page);
    return page;
  }

  /// Joins a freshly loaded newest page onto older messages already on screen.
  static List<Map<String, dynamic>> join (List<Map<String, dynamic>> shown, List<Map<String, dynamic>> newest) {
    final ids = newest.map((message) => message["id"]).toSet();
    final first = shown.indexWhere((message) => ids.contains(message["id"]));
    // No overlap: more than a page arrived meanwhile, so the older part would leave a gap.
    if (first < 0) return newest;
    return [...shown.sublist(0, first), ...newest];
  }

  /// Marks one attempt at sending. Trying again with the same one can't send twice.
  static String newClientRef () {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, "0")).join();
  }

  /// Sends a reply the lawyer has read and approved.
  static Future<Map<String, dynamic>> send (String chatId, String text, String clientRef) async {
    final answer = await UhiApi.call("POST", "/api/chats/$chatId/messages", {"text": text, "client_ref": clientRef});
    changes.value++;
    return Map<String, dynamic>.from(answer["data"]);
  }
}
