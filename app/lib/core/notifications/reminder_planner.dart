/// Pure planning of medicine and task reminders (no plugin, no clock) — easy to test.
/// Habit reminders are planned in features/habits/presentation/reminder_sync.dart.
library;

import 'package:timezone/timezone.dart' as tz;

import '../../app/routes.dart';
import '../../features/medications/domain/medication.dart';
import '../../features/tasks/domain/task.dart';
import '../../l10n/generated/app_localizations.dart';
import '../utils/local_dates.dart';
import 'notification_service.dart';

/// iOS keeps at most 64 pending notifications; the plan stays under this in total.
const maxPendingReminders = 60;

/// Medicines go first, then tasks; habits get what's left.
const maxMedicationReminders = 36;
const maxTaskReminders = 12;

const _medicationIdBase = 200000;
const _taskIdBase = 100000;

tz.TZDateTime _at(tz.TZDateTime now, String date, String time) {
  final d = date.split('-').map(int.parse).toList();
  final t = time.split(':').map(int.parse).toList();
  return tz.TZDateTime(now.location, d[0], d[1], d[2], t[0], t[1]);
}

/// One notification per upcoming dose that isn't taken / skipped yet, soonest first.
List<ScheduledReminder> planMedicationReminders({
  required List<Medication> medications,
  required List<Dose> Function(String date) dosesOn,
  required AppLocalizations l10n,
  required tz.TZDateTime now,
  int max = maxMedicationReminders,
  int daysAhead = 7,
}) {
  if (medications.isEmpty) return const [];
  final today = LocalDates.of(now);
  final result = <ScheduledReminder>[];
  for (var d = 0; d < daysAhead && result.length < max; d++) {
    final date = LocalDates.addDays(today, d);
    for (final dose in dosesOn(date)) {
      if (result.length >= max) break;
      if (dose.status != DoseStatus.pending) continue;
      final at = _at(now, date, dose.time);
      if (!at.isAfter(now)) continue;
      final m = dose.medication;
      result.add(ScheduledReminder(
        id: _medicationIdBase + result.length,
        at: at,
        title: '💊 ${l10n.notifMedTitle(m.name)}',
        body: m.dose == null || m.dose!.isEmpty ? l10n.notifMedBodyNoDose : l10n.notifMedBody(m.dose!),
        payload: Routes.today,
        kind: ReminderKind.medication,
      ));
    }
  }
  return result;
}

/// A reminder [TaskItem.reminderMinutes] before each upcoming unfinished task with a time.
List<ScheduledReminder> planTaskReminders({
  required List<({TaskItem task, String date})> upcoming,
  required AppLocalizations l10n,
  required tz.TZDateTime now,
  int max = maxTaskReminders,
}) {
  final candidates = <ScheduledReminder>[];
  for (final (:task, :date) in upcoming) {
    final due = _at(now, date, task.dueTime!);
    final at = due.subtract(Duration(minutes: task.reminderMinutes!));
    if (!at.isAfter(now)) continue;
    final hhmm = task.dueTime!;
    candidates.add(ScheduledReminder(
      id: 0,
      at: at,
      title: '📌 ${task.title}',
      body: task.reminderMinutes == 0 ? l10n.notifTaskNow : l10n.notifTaskAt(hhmm),
      payload: Routes.planner,
      kind: ReminderKind.task,
    ));
  }
  candidates.sort((a, b) => a.at.compareTo(b.at));
  return [
    for (final (i, r) in candidates.take(max).indexed)
      ScheduledReminder(id: _taskIdBase + i, at: r.at, title: r.title, body: r.body, payload: r.payload, kind: r.kind),
  ];
}
