// Renders the real app as a guest (no account, no server) to check the new everyday flow:
// Today → Planner → Me, and switching an optional section on.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/app/app.dart';
import 'package:growth/core/device/device_timezone.dart';
import 'package:growth/core/local/local_store.dart';
import 'package:growth/core/notifications/notification_service.dart';
import 'package:growth/core/storage/preferences.dart';
import 'package:growth/core/storage/token_storage.dart';
import 'package:growth/features/tasks/domain/task.dart';
import 'package:growth/features/tasks/data/tasks_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

class _NoNotifications extends NotificationService {
  int plans = 0;

  @override
  Future<void> init() async {}

  @override
  Future<String?> launchRoute() async => null;

  @override
  Future<void> replaceAll(List<ScheduledReminder> reminders, {required Map<ReminderKind, (String, String)> channels}) async =>
      plans++;
}

class _NoTokens implements TokenStorage {
  @override
  Future<AuthTokens?> read() async => null;

  @override
  Future<void> write(AuthTokens tokens) async {}

  @override
  Future<void> clear() async {}
}

Future<void> _settle(WidgetTester tester) async {
  // the ambient background animates forever, so never pumpAndSettle
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  tzdata.initializeTimeZones();

  testWidgets('a guest lands on Today, can plan, and can switch sections on', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'settings.locale': 'en'});
    final prefs = await SharedPreferences.getInstance();
    final store = await LocalStore.open(MemoryBackend());
    final notifications = _NoNotifications();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(notifications),
        localStoreProvider.overrideWithValue(store),
        deviceTimezoneProvider.overrideWithValue('UTC'),
        tokenStorageProvider.overrideWithValue(_NoTokens()),
      ],
      child: const GrowthApp(),
    ));
    await _settle(tester);

    // no login wall: Today, empty, with the three ways to start
    expect(find.text('Your day is clear'), findsOneWidget);
    expect(find.text('Add medicine'), findsOneWidget);
    // the simple bar: 4 tabs, no Money / Gym
    for (final tab in ['Today', 'Planner', 'Habits', 'Me']) {
      expect(find.text(tab), findsWidgets);
    }
    expect(find.text('Money'), findsNothing);

    // a task added offline shows up on Today with progress
    final container = ProviderScope.containerOf(tester.element(find.byType(GrowthApp)));
    await container.read(tasksRepositoryProvider).create(TaskDraft(title: 'Call mum', dueDate: _today()));
    await _settle(tester);
    expect(find.text('Call mum'), findsOneWidget);
    expect(find.text('0 of 1 done today'), findsOneWidget);
    expect(notifications.plans, greaterThan(0));

    // Planner
    await tester.tap(find.text('Planner').last);
    await _settle(tester);
    expect(find.text('Someday'), findsOneWidget);

    // Me: guest card, and switching Money on adds its tab
    await tester.tap(find.text('Me').last);
    await _settle(tester);
    expect(find.text("You're using Growth without an account"), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Extra sections'), 300, scrollable: find.byType(Scrollable).first);
    await _settle(tester);
    await tester.tap(find.byType(Switch).first);
    await _settle(tester);
    expect(find.text('Money'), findsWidgets);
  });
}

String _today() {
  final d = DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
