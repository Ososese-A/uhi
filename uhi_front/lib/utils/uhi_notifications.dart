import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:uhi/styles/uhi_colors.dart';

/// "AI model ready". New-message notifications need the server and come later.
/// A notification that fails never stops the rest of the app.
class UhiNotifications {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static const String _icon = "ic_notification";
  static bool _initialized = false;

  static Future<void> initialize () async {
    if (_initialized) return;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)),
    );
    _initialized = true;
  }

  static Future<void> requestPermission () async {
    try {
      await initialize();
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint("Uhi notifications: $e");
    }
  }

  static Future<void> showModelReady (String modelName) async {
    try {
      await initialize();
      await _plugin.show(
        id: 1,
        title: "$modelName ready",
        body: "Uhi can now summarise chats and draft replies offline.",
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            "uhi_info",
            "Uhi updates",
            channelDescription: "Downloads finished and other updates",
            icon: _icon,
            color: UhiColors.uhiViolet,
          ),
        ),
      );
    } catch (e) {
      debugPrint("Uhi notifications: $e");
    }
  }
}
