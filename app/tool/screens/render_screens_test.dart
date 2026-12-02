// Renders the main screens with sample data to PNGs for a visual check:
//   flutter test tool/screens/render_screens_test.dart --update-goldens
// Output: tool/screens/out/*.png (not committed). Emoji show as boxes (no emoji font in tests).
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/app/app.dart';
import 'package:growth/app/brand.dart';
import 'package:growth/core/device/device_timezone.dart';
import 'package:growth/core/local/local_store.dart';
import 'package:growth/core/notifications/notification_service.dart';
import 'package:growth/core/storage/preferences.dart';
import 'package:growth/core/storage/token_storage.dart';
import 'package:growth/core/utils/local_dates.dart';
import 'package:growth/features/habits/data/habits_repository.dart';
import 'package:growth/features/habits/domain/habit.dart';
import 'package:growth/features/medications/data/medications_repository.dart';
import 'package:growth/features/medications/domain/medication.dart';
import 'package:growth/features/tasks/data/tasks_repository.dart';
import 'package:growth/features/tasks/domain/task.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

class _NoNotifications extends NotificationService {
  @override
  Future<void> init() async {}
  @override
  Future<String?> launchRoute() async => null;
  @override
  Future<void> replaceAll(List<ScheduledReminder> r, {required Map<ReminderKind, (String, String)> channels}) async {}
}

class _NoTokens implements TokenStorage {
  @override
  Future<AuthTokens?> read() async => null;
  @override
  Future<void> write(AuthTokens tokens) async {}
  @override
  Future<void> clear() async {}
}

Future<void> _loadFonts() async {
  final loader = FontLoader(Brand.fontFamily);
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    loader.addFont(rootBundle.load('assets/fonts/ArkanPeyda-$w.ttf'));
  }
  await loader.load();
  final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  tzdata.initializeTimeZones();

  for (final dark in [false, true]) {
    testWidgets('render main screens (${dark ? 'dark' : 'light'})', (tester) async {
      await _loadFonts();
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({'settings.locale': 'en', if (dark) 'settings.themeMode': 'dark'});
      final prefs = await SharedPreferences.getInstance();
      final store = await LocalStore.open(MemoryBackend());

      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationServiceProvider.overrideWithValue(_NoNotifications()),
          localStoreProvider.overrideWithValue(store),
          deviceTimezoneProvider.overrideWithValue('UTC'),
          tokenStorageProvider.overrideWithValue(_NoTokens()),
        ],
        child: const GrowthApp(),
      ));
      await _settle(tester);

      // sample day
      final c = ProviderScope.containerOf(tester.element(find.byType(GrowthApp)));
      final today = LocalDates.of(DateTime.now());
      final meds = c.read(medicationsRepositoryProvider);
      await meds.create(MedicationDraft(name: 'Aspirin', dose: '100 mg', times: ['08:00'], startDate: today));
      await meds.create(MedicationDraft(name: 'Vitamin D', dose: '1 tablet', times: ['21:00'], startDate: today));
      await meds.setDose(meds.dosesOn(today).first, DoseStatus.taken);
      final tasks = c.read(tasksRepositoryProvider);
      final call = await tasks.create(TaskDraft(title: 'Call mum', dueDate: today));
      await tasks.create(TaskDraft(title: 'Dentist appointment', dueDate: today, dueTime: '16:30', reminderMinutes: 60));
      await tasks.create(TaskDraft(title: 'Buy groceries', dueDate: today, priority: TaskPriority.high));
      await tasks.setDone(call.id, today, done: true);
      final habits = c.read(habitsRepositoryProvider);
      final read = await habits.create(HabitDraft(
          kind: HabitKind.build,
          name: 'Read 20 pages',
          icon: 'book',
          color: '#7C5CFF',
          startedAt: DateTime.now().subtract(const Duration(days: 9))));
      for (var d = 1; d <= 6; d++) {
        await habits.setLog(read.id, LocalDates.addDays(today, -d), 'done');
      }
      await habits.create(HabitDraft(
          kind: HabitKind.build, name: 'Walk 8k steps', icon: 'walk', color: '#20C997', startedAt: DateTime.now()));
      await habits.create(HabitDraft(
          kind: HabitKind.quit,
          name: 'No smoking',
          icon: 'smoke',
          color: '#FF6B6B',
          startedAt: DateTime.now().subtract(const Duration(days: 12, hours: 3))));
      await habits.create(HabitDraft(
          kind: HabitKind.build, name: 'Drink water', icon: 'water', color: '#3BA9FF', startedAt: DateTime.now()));
      await _settle(tester);

      final out = Directory('tool/screens/out')..createSync(recursive: true);
      Future<void> shot(String name) async {
        await _settle(tester);
        await expectLater(find.byType(GrowthApp), matchesGoldenFile('out/${dark ? 'dark' : 'light'}_$name.png'));
      }

      await shot('1_today');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await shot('2_today_scrolled');
      for (final (tab, name) in [('Planner', '3_planner'), ('Habits', '4_habits'), ('Me', '5_me')]) {
        await tester.tap(find.text(tab).last);
        await shot(name);
      }
      expect(out.existsSync(), isTrue);
    });
  }
}
