import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uhi/main.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_storage.dart';

/// Set to a folder to save a picture of each screen there.
const String shots = String.fromEnvironment("SHOTS");

/// Files are read and written for real, one step at a time, so this gives them many short turns.
Future<void> settle (WidgetTester tester, {int times = 60}) async {
  for (var i = 0; i < times; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 3)));
    await tester.pump(const Duration(milliseconds: 15));
  }
}

Future<void> tap (WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> shot (WidgetTester tester, String name) async {
  if (shots.isEmpty) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile("$shots/$name.png"));
}

Future<void> open (WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(App());
  await settle(tester);
}

/// Takes the app off the screen, so its timers stop before the test ends.
Future<void> close (WidgetTester tester) async {
  await tester.pumpWidget(SizedBox());
  await settle(tester, times: 2);
}

void main() {
  late Directory temp;

  setUpAll(() async {
    for (final font in {
      "Instrument Serif": ["instrument_serif/InstrumentSerif-Regular", "instrument_serif/InstrumentSerif-Italic"],
      "Jet Brains Mono": ["jet_brains_mono/JetBrainsMono-Regular", "jet_brains_mono/JetBrainsMono-Bold"],
    }.entries) {
      final loader = FontLoader(font.key);
      for (final file in font.value) {
        loader.addFont(rootBundle.load("assets/fonts/$file.ttf"));
      }
      await loader.load();
    }
  });

  setUp(() async {
    temp = Directory.systemTemp.createTempSync("uhi_app_");
    UhiStorage.useRoot(temp);
    FlutterSecureStorage.setMockInitialValues({});
    await UhiApi.start();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  testWidgets("the samples can be read, sorted and answered without an account", (tester) async {
    await open(tester);
    await shot(tester, "1_welcome");
    await tap(tester, find.text("Try it with sample messages"));
    expect(find.text("Tunde A."), findsOneWidget);
    expect(find.text("Mr. Ibrahim"), findsNothing);
    await shot(tester, "2_home");

    await tap(tester, find.text("Tunde A."));
    expect(find.text("Is this person a client?"), findsOneWidget);
    await shot(tester, "3_chat");
    await tap(tester, find.text("Client"));
    expect(find.text("Is this person a client?"), findsNothing);

    await tester.enterText(find.byType(TextField), "Please send me a photo of the notice.");
    await settle(tester);
    await tap(tester, find.text("Send"));
    expect(find.text("Please send me a photo of the notice."), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    await shot(tester, "4_sent");

    await tap(tester, find.bySemanticsLabel("Back"));
    expect(find.text("Tunde A."), findsNothing);
    await tap(tester, find.textContaining("Clients"));
    expect(find.text("Tunde A."), findsOneWidget);
    await close(tester);
  });

  testWidgets("without a downloaded model, Draft explains the offline AI and sends nothing", (tester) async {
    await open(tester);
    await tap(tester, find.text("Try it with sample messages"));
    await tap(tester, find.text("Tunde A."));
    await tester.enterText(find.byType(TextField), "come on Monday");
    await settle(tester);
    await tap(tester, find.text("Draft"));
    expect(find.text("Offline AI"), findsOneWidget);
    await tap(tester, find.text("Open Settings"));
    expect(find.text("Download 2.6 GB"), findsOneWidget);
    expect(find.text("Download 3.7 GB"), findsOneWidget);
    await shot(tester, "5_settings");
    await close(tester);
  });

  testWidgets("signing up leads to the number and the office hours", (tester) async {
    final sent = <String, dynamic>{};
    final me = {
      "name": "Ada", "email": "ada@example.com", "allow_paid_messages": false, "directory_consent": false, "number": null,
      "office": {
        "timezone": "Africa/Lagos", "notice": "We are closed.", "notice_enabled": true,
        "days": {for (final day in ["mon", "tue", "wed", "thu", "fri", "sat"]) day: {"open": "09:00", "close": "17:00"}, "sun": null},
      },
    };
    UhiApi.client = MockClient((request) async {
      final body = request.body.isEmpty ? null : jsonDecode(request.body);
      if (body != null) sent[request.url.path] = body;
      return http.Response(jsonEncode({
        "data": switch (request.url.path) {
          "/api/auth/register" => {"access_token": "a1", "refresh_token": "r1"},
          "/api/me" => me,
          "/api/me/number" => {...body, "connected": false},
          "/api/me/office" => body,
          _ => [],
        }
      }), 200);
    });
    await tester.runAsync(() => UhiStorage.saveSetting("server", "https://uhi.test"));
    await open(tester);
    await tap(tester, find.text("Create an account"));
    await shot(tester, "6_account");
    final values = ["Ada", "ada@example.com", "a-long-password", "NG", "Property", "SC1"];
    for (var i = 0; i < values.length; i++) {
      await tester.ensureVisible(find.byType(TextField).at(i));
      await tester.enterText(find.byType(TextField).at(i), values[i]);
    }
    await tap(tester, find.text("Create account"));
    expect(sent["/api/auth/register"]["enrolment_number"], "SC1");

    expect(find.text("WhatsApp number"), findsOneWidget);
    await tap(tester, find.text("A new number for clients"));
    await tester.enterText(find.byType(TextField), "+234 801 234 5678");
    await shot(tester, "7_number");
    await tap(tester, find.text("Save and continue"));
    expect(sent["/api/me/number"], {"mode": "new", "phone": "+2348012345678"});

    expect(find.text("Office hours"), findsOneWidget);
    await shot(tester, "8_hours");
    await tap(tester, find.text("Save and open Uhi"));
    expect(sent["/api/me/office"]["days"]["sun"], isNull);
    expect(find.text("Uhi"), findsOneWidget);
    expect(find.textContaining("Nobody new."), findsOneWidget);
    await close(tester);
  });

  testWidgets("trying a reply again after a lost connection uses the same reference", (tester) async {
    final refs = <String>[];
    UhiApi.client = MockClient((request) async {
      final path = request.url.path;
      if (request.method == "POST") {
        final body = jsonDecode(request.body);
        refs.add(body["client_ref"]);
        if (refs.length == 1) throw const SocketException("down");
        return http.Response(jsonEncode({"data": {"id": "m2", "direction": "out", "source": "app", "type": "text", "text": body["text"], "status": "sent", "sent_at": "2026-01-05T10:05:00+00:00"}}), 201);
      }
      if (path.endsWith("/messages")) {
        return http.Response(jsonEncode({
          "data": [{"id": "m1", "direction": "in", "source": "client", "type": "text", "text": "Hello", "status": "received", "sent_at": "2026-01-05T10:00:00+00:00"}],
          "meta": {"has_more": false, "can_reply": true}
        }), 200);
      }
      if (path == "/api/me") return http.Response(jsonEncode({"data": {"office": {"days": {}}, "number": {"mode": "new", "phone": "+2348012345678", "connected": true}}}), 200);
      final isIgnored = request.url.query.contains("ignored");
      return http.Response(jsonEncode({"data": [if (!isIgnored) {"id": "c1", "name": "Bola", "phone": "+2348000000000", "kind": "new", "waiting_on": "lawyer", "last_message": "Hello", "last_message_at": "2026-01-05T10:00:00+00:00"}]}), 200);
    });
    FlutterSecureStorage.setMockInitialValues({"access": "a1", "refresh": "r1"});
    await tester.runAsync(() async {
      await UhiStorage.saveSetting("server", "https://uhi.test");
      await UhiApi.start();
    });
    await open(tester);
    await tap(tester, find.text("Bola"));
    await tester.enterText(find.byType(TextField), "Good morning");
    await settle(tester);
    await tap(tester, find.text("Send"));
    expect(find.textContaining("It will not be sent twice"), findsOneWidget);
    expect(find.text("Good morning"), findsOneWidget);
    await tap(tester, find.text("Send"));
    expect(refs, hasLength(2));
    expect(refs.toSet(), hasLength(1));
    await close(tester);
  });
}
