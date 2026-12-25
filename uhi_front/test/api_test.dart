import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_storage.dart';

http.Response answer (Object body, [int status = 200]) => http.Response(jsonEncode(body), status);

http.Response tokens (String number) => answer({"data": {"access_token": "a$number", "refresh_token": "r$number"}});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync("uhi_api_");
    UhiStorage.useRoot(temp);
    await UhiStorage.saveSetting("server", "https://uhi.test");
    FlutterSecureStorage.setMockInitialValues({"access": "a1", "refresh": "r1"});
    await UhiApi.start();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("an expired sign-in is renewed once for several calls", () async {
    var renewals = 0;
    UhiApi.client = MockClient((request) async {
      if (request.url.path == "/api/auth/refresh") {
        renewals++;
        expect(request.headers["Authorization"], "Bearer r1");
        return tokens("2");
      }
      if (request.headers["Authorization"] == "Bearer a1") return answer({"error": {}}, 401);
      return answer({"data": []});
    });

    await UhiChats.loadChats();
    expect(renewals, 1);
    expect(UhiApi.signedIn.value, isTrue);
  });

  test("a refused renewal signs out and removes the saved chats", () async {
    await UhiStorage.writeCache("chats", [{"id": "1"}]);
    UhiApi.client = MockClient((request) async => answer({"error": {"code": "SESSION_REVOKED"}}, 401));

    await expectLater(UhiChats.me(), throwsA(isA<UhiException>().having((e) => e.code, "code", "SIGNED_OUT")));
    expect(UhiApi.signedIn.value, isFalse);
    expect(await UhiChats.savedChats(), isEmpty);
  });

  test("losing the connection never signs out", () async {
    UhiApi.client = MockClient((request) async => throw const SocketException("down"));
    await expectLater(UhiChats.me(), throwsA(isA<UhiException>().having((e) => e.isOffline, "isOffline", isTrue)));
    expect(UhiApi.signedIn.value, isTrue);
  });

  test("an answer that arrives after signing out is not saved", () async {
    UhiApi.client = MockClient((request) async {
      if (request.url.path == "/api/auth/logout") return answer({"data": {}});
      await Future.delayed(const Duration(milliseconds: 50));
      return answer({"data": [{"id": "1", "kind": "client"}]});
    });
    final late = expectLater(UhiChats.loadChats(), throwsA(isA<UhiException>()));
    await UhiApi.logout();
    await late;
    expect(await UhiChats.savedChats(), isEmpty);
  });

  test("problems with a form are kept per field", () async {
    UhiApi.client = MockClient((request) async {
      expect(request.headers.containsKey("Authorization"), isFalse);
      return answer({"error": {"code": "VALIDATION_ERROR", "message": "Check the details.", "fields": {"email": "Enter a valid email address."}}}, 422);
    });
    await expectLater(
      UhiApi.register({"email": "nope"}),
      throwsA(isA<UhiException>().having((e) => e.fields["email"], "email", "Enter a valid email address."))
    );
  });

  test("an answer that isn't from Uhi is reported, not crashed on", () async {
    UhiApi.client = MockClient((request) async => http.Response("<html>Bad gateway</html>", 502));
    await expectLater(UhiChats.me(), throwsA(isA<UhiException>().having((e) => e.code, "code", "SERVER_ERROR")));
  });

  test("server addresses are https, or http on the same Wi-Fi", () {
    expect(UhiApi.cleanServer("uhi.up.railway.app/"), "https://uhi.up.railway.app");
    expect(UhiApi.cleanServer("http://192.168.1.20:5000"), "http://192.168.1.20:5000");
    for (final address in ["http://uhi.up.railway.app", "http://10.0.0.1.evil.com", "https://me:pw@uhi.app", "https://uhi.app/x", "ftp://uhi.app", "  "]) {
      expect(UhiApi.cleanServer(address), isNull, reason: address);
    }
  });
}
