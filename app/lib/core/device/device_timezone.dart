import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

/// The phone's IANA timezone ("Europe/Berlin"), read once in main(). Sent at sign-up so the server's
/// reports and reminders use the right day boundaries, and used for reminders while signed out.
final deviceTimezoneProvider = Provider<String>((ref) => 'UTC');

Future<String> readDeviceTimezone() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    return 'UTC';
  }
}
