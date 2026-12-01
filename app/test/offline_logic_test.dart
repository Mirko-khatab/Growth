// The offline ports of the server's habit / task logic. Cases mirror
// server/src/modules/habits/habits.domain.test.ts and tasks.domain.test.ts so the two stay in step.
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/utils/local_dates.dart';
import 'package:growth/features/habits/domain/habit.dart';
import 'package:growth/features/habits/domain/habit_logic.dart';
import 'package:growth/features/tasks/domain/task.dart';
import 'package:growth/features/tasks/domain/task_logic.dart';

const today = '2026-11-26'; // Thursday
const daily = Schedule.daily();

void main() {
  group('LocalDates', () {
    test('weekday, week start and day arithmetic', () {
      expect(LocalDates.isoWeekday('2026-11-23'), 1);
      expect(LocalDates.isoWeekday('2026-11-29'), 7);
      expect(LocalDates.weekStart(today), '2026-11-23');
      expect(LocalDates.addDays('2026-02-28', 1), '2026-03-01');
      expect(LocalDates.daysBetween('2026-11-20', today), 6);
      expect(LocalDates.addDays('2026-12-31', 1), '2027-01-01');
    });
  });

  group('buildStreak — daily', () {
    test('counts consecutive done days while today is pending', () {
      final r = buildStreak(
        schedule: daily,
        startDate: '2026-11-20',
        today: today,
        logs: {'2026-11-23': 'done', '2026-11-24': 'done', '2026-11-25': 'done'},
      );
      expect((r.current, r.best, r.unit, r.todayStatus), (3, 3, 'days', 'pending'));
    });

    test('resets on a missed day but remembers the best run', () {
      final r = buildStreak(
        schedule: daily,
        startDate: '2026-11-18',
        today: today,
        logs: {
          '2026-11-18': 'done',
          '2026-11-19': 'done',
          '2026-11-20': 'done',
          '2026-11-22': 'done',
          '2026-11-25': 'done',
        },
      );
      expect(r.best, 3);
      expect(r.current, 1);
    });

    test('skipped days are neutral; zeros before the start', () {
      expect(
        buildStreak(
          schedule: daily,
          startDate: '2026-11-23',
          today: today,
          logs: {'2026-11-23': 'done', '2026-11-24': 'skipped', '2026-11-25': 'done'},
        ).current,
        2,
      );
      expect(buildStreak(schedule: daily, startDate: '2026-12-01', today: today, logs: {}).current, 0);
    });
  });

  test('weekdays: unscheduled days are ignored, today not scheduled', () {
    final r = buildStreak(
      schedule: const Schedule.weekdays([1, 3, 5]),
      startDate: '2026-11-16',
      today: today,
      logs: {for (final d in ['16', '18', '20', '23', '25']) '2026-11-$d': 'done'},
    );
    expect(r.current, 5);
    expect(r.todayStatus, 'not_scheduled');
  });

  test('weekly: counts weeks that hit the target, breaks on a missed week', () {
    final ok = buildStreak(
      schedule: const Schedule.weekly(3),
      startDate: '2026-11-02',
      today: today,
      logs: {
        for (final d in ['02', '04', '06', '09', '10', '11', '17', '19', '21', '24']) '2026-11-$d': 'done',
      },
    );
    expect((ok.current, ok.best, ok.unit), (3, 3, 'weeks'));

    final broken = buildStreak(
      schedule: const Schedule.weekly(3),
      startDate: '2026-11-02',
      today: today,
      logs: {for (final d in ['02', '03', '04', '10']) '2026-11-$d': 'done'},
    );
    expect((broken.current, broken.best), (0, 1));
  });

  group('quitStats', () {
    // midday UTC keeps the local calendar day the same in any test-machine timezone from UTC-11 to UTC+11
    test('clean time from the start without relapses', () {
      final r = quitStats(
        startedAt: DateTime.utc(2026, 11, 1, 12),
        relapses: const [],
        now: DateTime.utc(2026, 11, 26, 12),
      );
      expect((r.currentDays, r.bestDays, r.totalCleanDays, r.todayStatus), (25, 25, 25, 'clean'));
    });

    test('a relapse restarts the counter and keeps the best run', () {
      final r = quitStats(
        startedAt: DateTime.utc(2026, 11, 1, 12),
        relapses: [DateTime.utc(2026, 11, 21, 12)],
        now: DateTime.utc(2026, 11, 26, 12),
      );
      expect(r.currentDays, 5);
      expect(r.bestDays, 20);
      expect(r.relapseCount, 1);
      expect(r.totalCleanDays, 24);
      expect(r.cleanSince, DateTime.utc(2026, 11, 21, 12));
    });

    test('marks today as a relapse day', () {
      final r = quitStats(
        startedAt: DateTime.utc(2026, 11, 1, 12),
        relapses: [DateTime.utc(2026, 11, 26, 11)],
        now: DateTime.utc(2026, 11, 26, 12),
      );
      expect(r.todayStatus, 'relapse');
    });
  });

  group('calendar & rates', () {
    test('labels build days and rates only completed days', () {
      const input = BuildCalendarInput(daily, '2026-11-23', today, {'2026-11-23': 'done', '2026-11-25': 'done'});
      expect(calendar(input, '2026-11-22', '2026-11-27').map((d) => d.status).toList(),
          ['before_start', 'done', 'missed', 'done', 'pending', 'future']);
      expect(periodRate(input, '2026-11-23', '2026-11-27'), closeTo(2 / 3, 1e-9));
      expect(successRate(const BuildCalendarInput(daily, today, today, {})), isNull);
    });

    test('quit days carry relapse counts', () {
      const input = QuitCalendarInput('2026-11-20', today, {'2026-11-24': 2});
      final days = calendar(input, '2026-11-23', today);
      expect(days.map((d) => d.status).toList(), ['clean', 'relapse', 'clean', 'pending']);
      expect(days[1].count, 2);
    });

    test('milestones', () {
      expect(nextMilestone(0), 1);
      expect(nextMilestone(7), 14);
      expect(nextMilestone(1000), isNull);
      expect(isMilestone(30), isTrue);
    });
  });

  group('task occurrences', () {
    test('one-off, daily with end, weekdays, monthly clamped to short months', () {
      bool on(Recurrence r, String? due, String date, {String? end}) =>
          occursOn(recurrence: r, dueDate: due, endDate: end, date: date);

      expect(on(Recurrence.none, '2026-12-08', '2026-12-08'), isTrue);
      expect(on(Recurrence.none, null, '2026-12-08'), isFalse);
      expect(on(const Recurrence(RecurrenceType.daily), '2026-12-01', '2026-11-30'), isFalse);
      expect(on(const Recurrence(RecurrenceType.daily), '2026-12-01', '2026-12-05', end: '2026-12-04'), isFalse);
      expect(on(const Recurrence(RecurrenceType.weekdays, [1, 3]), '2026-11-01', '2026-11-25'), isTrue); // Wed
      expect(on(const Recurrence(RecurrenceType.weekdays, [1, 3]), '2026-11-01', '2026-11-26'), isFalse); // Thu
      expect(on(const Recurrence(RecurrenceType.monthly), '2026-01-31', '2026-02-28'), isTrue);
      expect(on(const Recurrence(RecurrenceType.monthly), '2026-01-31', '2026-02-27'), isFalse);
    });
  });
}
