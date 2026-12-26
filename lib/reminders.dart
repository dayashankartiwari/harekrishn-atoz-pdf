import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// One reminder per document. A local notification at a chosen date and time, no internet needed.
class Reminders {
  Reminders._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  static int _id(String docId) => (int.tryParse(docId) ?? docId.hashCode) & 0x7fffffff;

  static String _key(String docId) => 'reminder_$docId';

  /// When the reminder of this document fires, or null when none is set (or it already passed).
  static Future<DateTime?> get(String docId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(docId));
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null || at.isBefore(DateTime.now())) return null;
    return at;
  }

  /// Asks for permission, then schedules. Returns false when the user did not allow notifications.
  static Future<bool> set({
    required String docId,
    required String title,
    required String body,
    required DateTime at,
  }) async {
    await _init();
    final allowed = defaultTargetPlatform == TargetPlatform.iOS
        ? await _plugin
              .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, badge: true, sound: true)
        : await _plugin
              .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission();
    if (allowed != true) return false;
    await _plugin.zonedSchedule(
      id: _id(docId),
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('reminders', 'Reminders'),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(docId), at.toIso8601String());
    return true;
  }

  static Future<void> remove(String docId) async {
    await _init();
    await _plugin.cancel(id: _id(docId));
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(docId));
  }
}
