import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// What is kept on the phone, in Android's private folder for the app:
///   `app documents/uhi/settings.json`   the AI model in use and the server address
///   `app documents/uhi/cache/*.json`    the last chats and messages seen, to read offline
///
/// The sign-in tokens are not here. They are in Android's Keystore (see UhiApi).
class UhiStorage {
  static Directory? _root;

  /// Lets tests point storage at a temporary folder.
  @visibleForTesting
  static void useRoot (Directory dir) {
    Directory("${dir.path}/cache").createSync(recursive: true);
    _root = dir;
  }

  static Future<Directory> root () async {
    if (_root != null) return _root!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory("${docs.path}/uhi");
    await Directory("${dir.path}/cache").create(recursive: true);
    _root = dir;
    return dir;
  }

  static Future<dynamic> _read (String name) async {
    final dir = await root();
    final file = File("${dir.path}/$name.json");
    try {
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write (String name, dynamic data) async {
    final dir = await root();
    final temp = File("${dir.path}/$name.${DateTime.now().microsecondsSinceEpoch}.tmp");
    await temp.writeAsString(jsonEncode(data));
    await temp.rename("${dir.path}/$name.json");
  }

  // ---------------------------------------------------------------- cache --

  static Future<dynamic> readCache (String name) => _read("cache/$name");

  static Future<void> writeCache (String name, dynamic data) => _write("cache/$name", data);

  /// Removes every saved chat, when signing out or deleting the account.
  static Future<void> clearCache () async {
    final dir = await root();
    final cache = Directory("${dir.path}/cache");
    if (await cache.exists()) await cache.delete(recursive: true);
    await cache.create(recursive: true);
  }

  // ------------------------------------------------------------- settings --

  static Future<Map<String, dynamic>> loadSettings () async {
    final saved = await _read("settings");
    return {
      "aiModel": "small",
      "server": "",
      if (saved is Map) ...Map<String, dynamic>.from(saved),
    };
  }

  static Future<void> saveSetting (String key, dynamic value) async {
    final settings = await loadSettings();
    settings[key] = value;
    await _write("settings", settings);
  }
}
