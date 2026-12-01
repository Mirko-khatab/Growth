import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// What a reminder is about — each kind gets its own Android channel (users can mute habits but keep medicines).
enum ReminderKind { habit, task, medication }

/// A notification to deliver at a wall-clock time in a given timezone.
class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    this.payload,
    this.kind = ReminderKind.habit,
  });

  final int id;
  final tz.TZDateTime at;
  final String title;
  final String body;

  /// route to open when tapped, e.g. `/habits/<id>`
  final String? payload;
  final ReminderKind kind;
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

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<bool> requestPermission() async {
    await init();
    if (Platform.isAndroid) return await _android?.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Medicines should ring on the minute. Android 12+ asks the user to allow exact alarms;
  /// without it, reminders still arrive, just possibly a few minutes late.
  Future<void> requestExactAlarms() async {
    if (!Platform.isAndroid) return;
    if (await _android?.canScheduleExactNotifications() ?? true) return;
    await _android?.requestExactAlarmsPermission();
  }

  /// Replaces every pending reminder with [reminders]. One planner owns all of them (habits, tasks,
  /// medicines), so nothing here ever cancels another feature's reminders by accident.
  Future<void> replaceAll(
    List<ScheduledReminder> reminders, {
    required Map<ReminderKind, (String name, String description)> channels,
  }) async {
    await init();
    await _plugin.cancelAll();
    final exact = Platform.isAndroid ? await _android?.canScheduleExactNotifications() ?? false : true;

    for (final r in reminders) {
      final (name, description) = channels[r.kind]!;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          // the habit channel keeps its original id so existing user settings carry over
          r.kind == ReminderKind.habit ? 'habit_reminders' : '${r.kind.name}_reminders',
          name,
          channelDescription: description,
          importance: r.kind == ReminderKind.medication ? Importance.max : Importance.high,
          priority: Priority.high,
          category: r.kind == ReminderKind.medication ? AndroidNotificationCategory.reminder : null,
          styleInformation: const BigTextStyleInformation(''),
        ),
        iOS: DarwinNotificationDetails(
          interruptionLevel: r.kind == ReminderKind.medication ? InterruptionLevel.timeSensitive : null,
        ),
      );
      await _plugin.zonedSchedule(
        r.id,
        r.title,
        r.body,
        r.at,
        details,
        payload: r.payload,
        // medicines exact when allowed; habits / tasks inexact (no special permission, a minute late is fine)
        androidScheduleMode: r.kind == ReminderKind.medication && exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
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
