import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:uhi/utils/uhi_demo.dart';
import 'package:uhi/utils/uhi_storage.dart';

/// Something the server refused, or a connection that failed. [message] can be
/// shown to the lawyer as it is.
class UhiException implements Exception {
  final String code;
  final String message;

  /// What is wrong with each field of a form.
  final Map<String, String> fields;

  /// A link that opens WhatsApp with the reply already written.
  final String? openWhatsapp;

  UhiException(this.code, this.message, {this.fields = const {}, this.openWhatsapp});

  bool get isOffline => code == "OFFLINE";

  @override
  String toString () => message;
}

/// Every call to the Uhi server, and the sign-in.
///
/// In demo mode nothing leaves the phone: [UhiDemo] answers with made-up
/// messages instead.
class UhiApi {
  /// Set when building: `flutter build apk --dart-define=UHI_SERVER=https://...`
  /// An address typed on the sign-in screen wins over it.
  static const String builtInServer = String.fromEnvironment("UHI_SERVER");
  static const Duration _timeout = Duration(seconds: 20);
  static const FlutterSecureStorage _vault = FlutterSecureStorage();

  static http.Client client = http.Client();
  static String? _access;
  static String? _refresh;
  static Future<void>? _refreshing;

  /// Changes at every sign-in and sign-out, so a late answer for one account
  /// is never saved for the next.
  static int _session = 0;

  /// False after signing out, or when the server ended the session.
  static final ValueNotifier<bool> signedIn = ValueNotifier<bool>(false);

  static bool get isDemo => _access == "demo";

  /// Picks up the last sign-in. Works without a connection.
  static Future<void> start () async {
    try {
      _access = await _vault.read(key: "access");
      _refresh = await _vault.read(key: "refresh");
    } catch (_) {
      // A Keystore that can't be read (after a restore, for example) means signing in again.
      _access = null;
      _refresh = null;
    }
    signedIn.value = _refresh != null;
  }

  static Future<void> _keep (Map tokens) async {
    _access = tokens["access_token"];
    _refresh = tokens["refresh_token"];
    await _vault.write(key: "access", value: _access);
    await _vault.write(key: "refresh", value: _refresh);
    signedIn.value = true;
  }

  static Future<void> _forget () async {
    _session++;
    _access = null;
    _refresh = null;
    await _vault.delete(key: "access");
    await _vault.delete(key: "refresh");
    await UhiStorage.clearCache();
    signedIn.value = false;
  }

  // --------------------------------------------------------------- server --

  static Future<String> server () async {
    final settings = await UhiStorage.loadSettings();
    final typed = settings["server"].toString();
    return typed.isEmpty ? builtInServer : typed;
  }

  /// Returns the address to save, or null if it can't be used. Plain http is
  /// only for a server on the same Wi-Fi, because it can be read on the way.
  static String? cleanServer (String input) {
    var text = input.trim().replaceAll(RegExp(r"/+$"), "");
    if (text.isEmpty) return null;
    if (!text.contains("://")) text = "https://$text";
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty || uri.path.isNotEmpty || uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) return null;
    if (uri.scheme == "https") return text;
    final isLocal = uri.host == "localhost" ||
        RegExp(r"^(127|10)\.\d+\.\d+\.\d+$|^192\.168\.\d+\.\d+$|^172\.(1[6-9]|2\d|3[01])\.\d+\.\d+$").hasMatch(uri.host);
    return uri.scheme == "http" && isLocal ? text : null;
  }

  // ---------------------------------------------------------------- calls --

  /// Returns the whole answer: {"data": ..., "meta": ...}.
  static Future<Map<String, dynamic>> call (String method, String path, [Map<String, dynamic>? body]) async {
    if (isDemo) return UhiDemo.answer(method, path, body);

    final used = _access;
    final session = _session;
    final isSignIn = path == "/api/auth/login" || path == "/api/auth/register";
    var response = await _send(method, path, body, isSignIn ? null : used);
    if (response.statusCode == 401 && _refresh != null && !isSignIn) {
      // Another call may have renewed the sign-in while this one was waiting.
      if (_access == used) await _renew();
      response = await _send(method, path, body, _access);
    }
    if (session != _session) throw _signedOut();
    return _read(response);
  }

  static UhiException _signedOut () => UhiException("SIGNED_OUT", "You have been signed out. Sign in again.");

  static Future<http.Response> _send (String method, String path, Map<String, dynamic>? body, String? token) async {
    final address = await server();
    if (address.isEmpty) {
      throw UhiException("NO_SERVER", "Add your server's address first, or try Uhi with sample messages.");
    }
    final request = http.Request(method, Uri.parse("$address$path"));
    // A redirect could carry the sign-in to another address.
    request.followRedirects = false;
    if (token != null) request.headers["Authorization"] = "Bearer $token";
    if (body != null) {
      request.headers["Content-Type"] = "application/json";
      request.body = jsonEncode(body);
    }
    try {
      return await client.send(request).then(http.Response.fromStream).timeout(_timeout);
    } catch (_) {
      throw UhiException("OFFLINE", "Uhi can't reach the server. Check your connection and try again.");
    }
  }

  static Map<String, dynamic> _read (http.Response response) {
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (response.statusCode < 300 && data is Map && data.containsKey("data")) return Map<String, dynamic>.from(data);

    final error = data is Map && data["error"] is Map ? data["error"] as Map : const {};
    throw UhiException(
      (error["code"] ?? "SERVER_ERROR").toString(),
      (error["message"] ?? "The server gave an answer Uhi can't read. Try again later.").toString(),
      fields: {
        if (error["fields"] is Map)
          for (final field in (error["fields"] as Map).entries) field.key.toString(): field.value.toString(),
      },
      openWhatsapp: error["open_whatsapp"]?.toString(),
    );
  }

  /// Renews the sign-in once, however many calls need it: the server ends the
  /// session if the same refresh token is used twice.
  static Future<void> _renew () {
    return _refreshing ??= () async {
      try {
        final response = await _send("POST", "/api/auth/refresh", null, _refresh);
        if (response.statusCode == 401) {
          await _forget();
          throw _signedOut();
        }
        await _keep(_read(response)["data"]);
      } finally {
        _refreshing = null;
      }
    }();
  }

  // ------------------------------------------------------------- sign-in --

  static Future<void> register (Map<String, dynamic> details) async {
    await _keep((await call("POST", "/api/auth/register", details))["data"]);
  }

  static Future<void> login (String email, String password) async {
    await _keep((await call("POST", "/api/auth/login", {"email": email, "password": password}))["data"]);
  }

  static Future<void> startDemo () async {
    await UhiDemo.reset();
    await _keep({"access_token": "demo", "refresh_token": "demo"});
  }

  /// Signs out on the phone even when the server can't be reached.
  static Future<void> logout () async {
    try {
      await call("POST", "/api/auth/logout");
    } catch (_) {}
    await _forget();
  }

  static Future<void> deleteAccount (String password) async {
    await call("DELETE", "/api/me", {"password": password});
    await _forget();
  }
}
