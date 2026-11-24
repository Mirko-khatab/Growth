import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A notification to deliver at a wall-clock time in a given timezone.
class ScheduledReminder {
  const ScheduledReminder({required this.id, required this.at, required this.title, required this.body, this.payload});

  final int id;
  final tz.TZDateTime at;
  final String title;
  final String body;

  /// route to open when tapped, e.g. `/habits/<id>`
  final String? payload;
}

/// Thin wrapper around flutter_local_notifications so the rest of the app never touches the plugin.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  /// Called with the payload (a route) when the user taps a notification.
  void Function(String route)? onOpen;

  Future<void> init() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // permission is requested later, in context, when the user adds a reminder
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) onOpen?.call(r.payload!);
      },
    );
    _initialized = true;
  }

  /// The route of the notification that cold-started the app, if any.
  Future<String?> launchRoute() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true ? details!.notificationResponse?.payload : null;
  }

  Future<bool> requestPermission() async {
    await init();
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Replaces every pending reminder with [reminders].
  Future<void> replaceAll(List<ScheduledReminder> reminders,
      {required String channelName, required String channelDescription}) async {
    await init();
    await _plugin.cancelAll();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'habit_reminders',
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: const BigTextStyleInformation(''),
      ),
      iOS: const DarwinNotificationDetails(),
    );
    for (final r in reminders) {
      await _plugin.zonedSchedule(
        r.id,
        r.title,
        r.body,
        r.at,
        details,
        payload: r.payload,
        // inexact: no SCHEDULE_EXACT_ALARM permission needed; a minute late is fine for motivation
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  static tz.Location location(String timezone) {
    try {
      return tz.getLocation(timezone);
    } catch (_) {
      return tz.UTC;
    }
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService());
