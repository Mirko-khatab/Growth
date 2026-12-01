import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/device/device_timezone.dart';
import 'core/local/local_store.dart';
import 'core/notifications/notification_service.dart';
import 'core/storage/preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // edge-to-edge so the ambient background shows behind the system bars
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
  );

  final prefs = await SharedPreferences.getInstance();
  // loads the timezone database too, which reminder planning needs
  final notifications = NotificationService();
  await notifications.init();
  // habits, tasks and the journal live on the phone (offline + guest use) and sync when signed in
  final store = await LocalStore.open(await SqliteBackend.open());
  final timezone = await readDeviceTimezone();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(notifications),
        localStoreProvider.overrideWithValue(store),
        deviceTimezoneProvider.overrideWithValue(timezone),
      ],
      child: const GrowthApp(),
    ),
  );
}
