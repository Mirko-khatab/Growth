import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/routes.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/device/device_timezone.dart';
import '../../../core/local/local_store.dart';
import '../../../core/notifications/reminder_planner.dart';
import '../../../core/utils/local_dates.dart';
import '../../medications/data/medications_repository.dart';
import '../../medications/presentation/medications_providers.dart';
import '../../tasks/data/tasks_repository.dart';
import '../data/habits_repository.dart';
import '../domain/habit.dart';
import 'habits_providers.dart';

typedef Quote = ({String text, String audience});

/// Localized motivational quotes, cached for the session.
/// Public endpoint, so guests get them too; offline the reminders fall back to the user's own "why".
final quotesProvider = FutureProvider<List<Quote>>((ref) async {
  ref.watch(effectiveLocaleProvider);
  try {
    return await ref.read(habitsRepositoryProvider).quotes();
  } catch (_) {
    return const [];
  }
});

const _daysAhead = 7;

/// Plans the next week of reminders. Pure: no plugin, no clock — easy to test.
///
/// Each day gets its own notification (instead of one repeating one) so the text can
/// change: a different quote, the user's own "why", and the projected streak count.
List<ScheduledReminder> planReminders({
  required List<Habit> habits,
  required List<Quote> quotes,
  required AppLocalizations l10n,
  required tz.TZDateTime now,
  /// what's left of the notification budget after medicines and tasks
  int maxPending = maxPendingReminders,
}) {
  final slots = habits.fold<int>(0, (sum, h) => sum + h.reminderTimes.length);
  if (slots == 0 || maxPending <= 0) return const [];
  final days = math.max(1, math.min(_daysAhead, maxPending ~/ slots));
  final result = <ScheduledReminder>[];

  for (final (hi, habit) in habits.indexed) {
    final pool = quotes.where((q) => q.audience == 'any' || q.audience == habit.kind.name).toList();
    for (final (ri, time) in habit.reminderTimes.indexed) {
      final [hour, minute] = time.split(':').map(int.parse).toList();
      for (var d = 0; d < days; d++) {
        final at = tz.TZDateTime(now.location, now.year, now.month, now.day + d, hour, minute);
        if (!at.isAfter(now)) continue;
        if (!habit.isQuit) {
          if (!habit.schedule.includes(at)) continue;
          // already checked in today — don't nag
          if (d == 0 && habit.stats.isHandledToday) continue;
        }

        // alternate between the user's own "why" and a rotating quote
        final quote = pool.isEmpty ? null : pool[(at.day + hi * 3 + ri) % pool.length].text;
        final body = habit.why != null && (d.isEven || quote == null) ? habit.why! : (quote ?? '');
        final title = habit.isQuit
            ? l10n.notifQuitTitle(habit.name, _projectedCleanDays(habit, at))
            : '🔥 ${l10n.notifBuildTitle(habit.name)}';

        result.add(ScheduledReminder(
          // stable, collision-free ids: habit index · reminder index · day
          id: hi * 1000 + ri * 10 + d,
          at: at,
          title: title,
          body: body,
          payload: Routes.habitDetail(habit.id),
        ));
      }
    }
  }
  // many reminder times can outgrow the budget even at one day ahead
  return result.take(maxPending).toList();
}

int _projectedCleanDays(Habit habit, DateTime at) {
  final since = habit.stats.cleanSince;
  return since == null ? habit.stats.currentStreak : math.max(0, at.difference(since).inDays);
}

/// Watched by the home shell: whenever habits, tasks, medicines, quotes or the language change, every
/// pending reminder is planned again in one go — medicines first, then tasks, then habits — within the
/// iOS limit of 64 pending notifications.
final reminderSyncProvider = Provider<void>((ref) {
  final habits = ref.watch(habitsControllerProvider).valueOrNull;
  final quotes = ref.watch(quotesProvider).valueOrNull ?? const [];
  final medications = ref.watch(medicationsProvider);
  ref
    ..watch(localTableProvider(LocalTables.tasks))
    ..watch(localTableProvider(LocalTables.taskCompletions))
    ..watch(localTableProvider(LocalTables.medicationLogs));
  final locale = ref.watch(effectiveLocaleProvider);
  if (habits == null) return;

  final service = ref.read(notificationServiceProvider);
  final l10n = lookupAppLocalizations(locale);
  // reminders fire on the phone's clock, wherever the user is right now
  final now = tz.TZDateTime.now(NotificationService.location(ref.watch(deviceTimezoneProvider)));
  final today = LocalDates.of(now);

  final meds = planMedicationReminders(
    medications: medications,
    dosesOn: ref.read(medicationsRepositoryProvider).dosesOn,
    l10n: l10n,
    now: now,
  );
  final tasks = planTaskReminders(
    upcoming: ref.read(tasksRepositoryProvider).withReminders(today, LocalDates.addDays(today, 13)),
    l10n: l10n,
    now: now,
  );
  final habitPlan = planReminders(
    habits: habits,
    quotes: quotes,
    l10n: l10n,
    now: now,
    maxPending: maxPendingReminders - meds.length - tasks.length,
  );

  service.replaceAll([...meds, ...tasks, ...habitPlan], channels: {
    ReminderKind.habit: (l10n.notifChannelName, l10n.notifChannelDescription),
    ReminderKind.task: (l10n.notifChannelTasks, l10n.notifChannelTasksDescription),
    ReminderKind.medication: (l10n.notifChannelMeds, l10n.notifChannelMedsDescription),
  });
});