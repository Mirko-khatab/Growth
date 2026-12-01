/// Streaks, quit counters, calendars and success rates — a line-by-line port of
/// server/src/modules/habits/habits.domain.ts so habits work offline. Keep the two in step.
library;

import '../../../core/utils/local_dates.dart';
import 'habit.dart';

typedef D = LocalDates;

const milestones = [1, 3, 7, 14, 21, 30, 60, 90, 120, 180, 270, 365, 500, 730, 1000];

int? nextMilestone(int current) => milestones.where((m) => m > current).firstOrNull;

bool isMilestone(int value) => milestones.contains(value);

bool isScheduled(Schedule schedule, String date) =>
    schedule.type != ScheduleType.weekdays || schedule.days.contains(D.isoWeekday(date));

// ─────────── build habits ───────────

class StreakResult {
  const StreakResult(this.current, this.best, this.unit, this.todayStatus);

  final int current;
  final int best;

  /// "days" | "weeks"
  final String unit;

  /// done | skipped | pending | not_scheduled
  final String todayStatus;
}

/// See the server's buildStreak for the rules: done +1, skipped / unscheduled neutral,
/// today pending, anything else resets. Weekly habits count weeks with ≥ N done days.
StreakResult buildStreak({
  required Schedule schedule,
  required String startDate,
  required String today,
  required Map<String, String> logs,
}) {
  final todayStatus = logs[today] ?? (isScheduled(schedule, today) ? 'pending' : 'not_scheduled');
  final weekly = schedule.type == ScheduleType.weekly;

  if (D.daysBetween(startDate, today) < 0) return StreakResult(0, 0, weekly ? 'weeks' : 'days', todayStatus);

  if (weekly) {
    final target = schedule.timesPerWeek ?? 1;
    final firstWeek = D.weekStart(startDate);
    final thisWeek = D.weekStart(today);
    var run = 0;
    var best = 0;
    for (var w = firstWeek; D.daysBetween(w, thisWeek) >= 0; w = D.addDays(w, 7)) {
      var done = 0;
      for (var i = 0; i < 7; i++) {
        if (logs[D.addDays(w, i)] == 'done') done++;
      }
      if (done >= target) {
        run++;
        if (run > best) best = run;
      } else if (w != thisWeek && w != firstWeek) {
        run = 0;
      }
    }
    return StreakResult(run, best, 'weeks', todayStatus);
  }

  var run = 0;
  var best = 0;
  for (var d = startDate; D.daysBetween(d, today) >= 0; d = D.addDays(d, 1)) {
    final status = logs[d];
    if (status == 'done') {
      run++;
      if (run > best) best = run;
    } else if (status == 'skipped' || !isScheduled(schedule, d) || d == today) {
      continue;
    } else {
      run = 0;
    }
  }
  return StreakResult(run, best, 'days', todayStatus);
}

// ─────────── quit habits ───────────

class QuitResult {
  const QuitResult({
    required this.cleanSince,
    required this.currentDays,
    required this.bestDays,
    required this.totalCleanDays,
    required this.relapseCount,
    required this.todayStatus,
  });

  final DateTime cleanSince;
  final int currentDays;
  final int bestDays;
  final int totalCleanDays;
  final int relapseCount;

  /// clean | relapse
  final String todayStatus;
}

QuitResult quitStats({required DateTime startedAt, required List<DateTime> relapses, required DateTime now}) {
  final events = relapses.where((r) => !r.isBefore(startedAt) && !r.isAfter(now)).toList()..sort();
  int fullDays(DateTime from, DateTime to) {
    final d = to.difference(from).inMilliseconds ~/ Duration.millisecondsPerDay;
    return d < 0 ? 0 : d;
  }

  var bestDays = 0;
  var previous = startedAt;
  for (final r in events) {
    final days = fullDays(previous, r);
    if (days > bestDays) bestDays = days;
    previous = r;
  }
  final currentDays = fullDays(previous, now);
  if (currentDays > bestDays) bestDays = currentDays;

  final today = D.of(now);
  final relapseDays = events.map(D.of).toSet();
  final completed = D.daysBetween(D.of(startedAt), today);
  final relapseDaysBeforeToday = relapseDays.where((d) => d != today).length;
  final clean = (completed < 0 ? 0 : completed) - relapseDaysBeforeToday;

  return QuitResult(
    cleanSince: previous,
    currentDays: currentDays,
    bestDays: bestDays,
    totalCleanDays: clean < 0 ? 0 : clean,
    relapseCount: events.length,
    todayStatus: relapseDays.contains(today) ? 'relapse' : 'clean',
  );
}

// ─────────── calendar & rates ───────────

/// What a habit's history looks like, for calendars and rates.
sealed class CalendarInput {
  const CalendarInput(this.startDate, this.today);

  final String startDate;
  final String today;
}

class BuildCalendarInput extends CalendarInput {
  const BuildCalendarInput(this.schedule, super.startDate, super.today, this.logs);

  final Schedule schedule;
  final Map<String, String> logs;
}

class QuitCalendarInput extends CalendarInput {
  const QuitCalendarInput(super.startDate, super.today, this.relapseCounts);

  final Map<String, int> relapseCounts;
}

/// One day as (status, relapse count).
({String date, String status, int? count}) dayStatus(CalendarInput input, String date) {
  if (D.daysBetween(input.startDate, date) < 0) return (date: date, status: 'before_start', count: null);
  if (D.daysBetween(date, input.today) < 0) return (date: date, status: 'future', count: null);

  switch (input) {
    case QuitCalendarInput(:final relapseCounts):
      final count = relapseCounts[date] ?? 0;
      if (count > 0) return (date: date, status: 'relapse', count: count);
      return (date: date, status: date == input.today ? 'pending' : 'clean', count: null);
    case BuildCalendarInput(:final logs, :final schedule):
      final log = logs[date];
      if (log != null) return (date: date, status: log, count: null);
      if (schedule.type == ScheduleType.weekly) {
        return (date: date, status: date == input.today ? 'pending' : 'open', count: null);
      }
      if (!isScheduled(schedule, date)) return (date: date, status: 'not_scheduled', count: null);
      return (date: date, status: date == input.today ? 'pending' : 'missed', count: null);
  }
}

List<({String date, String status, int? count})> calendar(CalendarInput input, String from, String to) => [
      for (var d = from; D.daysBetween(d, to) >= 0; d = D.addDays(d, 1)) dayStatus(input, d),
    ];

/// Success over the last [window] completed days (today excluded).
double? successRate(CalendarInput input, {int window = 30}) {
  final yesterday = D.addDays(input.today, -1);
  return _rateOf(input, calendar(input, D.addDays(yesterday, -(window - 1)), yesterday));
}

double? periodRate(CalendarInput input, String from, String to) => _rateOf(input, calendar(input, from, to));

double? _rateOf(CalendarInput input, List<({String date, String status, int? count})> days) {
  if (input is BuildCalendarInput && input.schedule.type == ScheduleType.weekly) {
    final tracked = days.where((d) => d.status != 'before_start' && d.status != 'future').length;
    if (tracked == 0) return null;
    final expected = (input.schedule.timesPerWeek ?? 1) * tracked / 7;
    final done = days.where((d) => d.status == 'done').length;
    final rate = done / expected;
    return rate > 1 ? 1 : rate;
  }
  final good = days.where((d) => d.status == 'done' || d.status == 'clean').length;
  final bad = days.where((d) => d.status == 'missed' || d.status == 'relapse').length;
  return good + bad == 0 ? null : good / (good + bad);
}
