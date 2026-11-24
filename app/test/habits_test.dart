import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/utils/money.dart';
import 'package:growth/features/habits/domain/habit.dart';
import 'package:growth/features/habits/presentation/reminder_sync.dart';
import 'package:growth/l10n/generated/app_localizations.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

Habit habit({
  required String id,
  HabitKind kind = HabitKind.build,
  Schedule schedule = const Schedule.daily(),
  List<String> reminders = const ['21:00'],
  String todayStatus = 'pending',
  String? why,
  DateTime? cleanSince,
}) =>
    Habit(
      id: id,
      kind: kind,
      name: 'Habit $id',
      icon: 'spark',
      color: '#45C1BE',
      schedule: schedule,
      startedAt: DateTime(2026, 11, 1),
      startDate: '2026-11-01',
      costPerDay: null,
      minutesPerDay: null,
      why: why,
      reminderTimes: reminders,
      archived: false,
      stats: HabitStats(
        currentStreak: 5,
        bestStreak: 5,
        streakUnit: 'days',
        todayStatus: todayStatus,
        nextMilestone: 7,
        successRate30d: null,
        cleanSince: cleanSince,
      ),
    );

void main() {
  group('Money', () {
    test('parses decimals per currency', () {
      expect(Money.tryParse('12.5', Currency.usd)!.amountMinor, BigInt.from(1250));
      expect(Money.tryParse('15,000', Currency.iqd)!.amountMinor, BigInt.from(15000));
      expect(Money.tryParse('1.5', Currency.iqd), isNull);
      expect(Money.tryParse('abc', Currency.usd), isNull);
    });

    test('formats with grouping and currency', () {
      expect(Money(BigInt.from(123450), Currency.usd).format('en'), r'$1,234.50');
      expect(Money(BigInt.from(1500000), Currency.iqd).format('en'), '1,500,000 IQD');
      expect(Money(BigInt.from(1500000), Currency.iqd).format('ckb'), '1,500,000 د.ع');
      expect(Money(BigInt.from(5), Currency.usd).decimal, '0.05');
    });
  });

  test('Schedule.weekdays only includes chosen days', () {
    const s = Schedule.weekdays([1, 3, 5]);
    expect(s.includes(DateTime(2026, 11, 23)), isTrue); // Monday
    expect(s.includes(DateTime(2026, 11, 24)), isFalse); // Tuesday
    expect(const Schedule.daily().includes(DateTime(2026, 11, 24)), isTrue);
  });

  group('planReminders', () {
    late tz.Location baghdad;
    final l10n = lookupAppLocalizations(const Locale('en'));
    final quotes = <Quote>[(text: 'Keep going', audience: 'any'), (text: 'Stay clean', audience: 'quit')];

    setUpAll(() {
      tzdata.initializeTimeZones();
      baghdad = tz.getLocation('Asia/Baghdad');
    });

    test('schedules the next 7 days, skipping times already passed', () {
      final now = tz.TZDateTime(baghdad, 2026, 11, 24, 22, 0); // after 21:00
      final plan = planReminders(habits: [habit(id: 'a')], quotes: quotes, l10n: l10n, now: now);
      expect(plan, hasLength(6)); // today's 21:00 already passed
      expect(plan.first.at, tz.TZDateTime(baghdad, 2026, 11, 25, 21, 0));
      expect(plan.first.payload, '/habits/a');
    });

    test("doesn't nag when today is already checked in, and respects weekdays", () {
      final now = tz.TZDateTime(baghdad, 2026, 11, 24, 8, 0); // Tuesday morning
      final done = planReminders(habits: [habit(id: 'a', todayStatus: 'done')], quotes: quotes, l10n: l10n, now: now);
      expect(done.any((r) => r.at.day == 24), isFalse);

      final mwf = planReminders(
        habits: [
          habit(id: 'b', schedule: const Schedule.weekdays([1, 3, 5]))
        ],
        quotes: quotes,
        l10n: l10n,
        now: now,
      );
      expect(mwf.map((r) => r.at.weekday).toSet(), {1, 3, 5});
    });

    test('quit reminders show the projected clean-day count', () {
      final now = tz.TZDateTime(baghdad, 2026, 11, 24, 8, 0);
      final plan = planReminders(
        habits: [habit(id: 'q', kind: HabitKind.quit, cleanSince: DateTime.utc(2026, 11, 14, 6))],
        quotes: quotes,
        l10n: l10n,
        now: now,
      );
      expect(plan.first.title, contains('10 days clean'));
      expect(plan.first.body, isNotEmpty);
    });

    test('stays under the iOS pending-notification limit', () {
      final now = tz.TZDateTime(baghdad, 2026, 11, 24, 0, 1);
      final many = [
        for (var i = 0; i < 10; i++) habit(id: '$i', reminders: ['08:00', '13:00', '21:00']),
      ];
      expect(planReminders(habits: many, quotes: quotes, l10n: l10n, now: now).length, lessThanOrEqualTo(60));
    });
  });
}
