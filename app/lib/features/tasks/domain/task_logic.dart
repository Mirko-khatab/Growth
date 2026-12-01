/// When a task occurs and how a range of days went — a port of server/src/modules/tasks/tasks.domain.ts.
library;

import '../../../core/utils/local_dates.dart';
import 'task.dart';

/// Does the task have an occurrence on [date]?
bool occursOn({required Recurrence recurrence, required String? dueDate, required String? endDate, required String date}) {
  if (dueDate == null) return false;
  if (recurrence.type == RecurrenceType.none) return dueDate == date;
  if (LocalDates.daysBetween(dueDate, date) < 0) return false;
  if (endDate != null && LocalDates.daysBetween(date, endDate) < 0) return false;

  switch (recurrence.type) {
    case RecurrenceType.none:
    case RecurrenceType.daily:
      return true;
    case RecurrenceType.weekdays:
      return recurrence.days.contains(LocalDates.isoWeekday(date));
    case RecurrenceType.monthly:
      // the 31st recurs on the last day of shorter months
      final p = date.split('-').map(int.parse).toList();
      final anchor = int.parse(dueDate.substring(8, 10));
      final last = LocalDates.daysInMonth(p[0], p[1]);
      return p[2] == (anchor < last ? anchor : last);
  }
}

bool taskOccursOn(TaskItem t, String date) =>
    occursOn(recurrence: t.recurrence, dueDate: t.dueDate, endDate: t.endDate, date: date);

String completionKey(String taskId, String date) => '$taskId|$date';

/// Per-day due / done counts over [from, to].
List<DaySummary> summarize(Iterable<TaskItem> tasks, Set<String> completions, String from, String to) => [
      for (var date = from; LocalDates.daysBetween(date, to) >= 0; date = LocalDates.addDays(date, 1))
        () {
          var due = 0;
          var done = 0;
          for (final t in tasks) {
            if (!taskOccursOn(t, date)) continue;
            due++;
            if (completions.contains(completionKey(t.id, date))) done++;
          }
          return DaySummary(date: date, due: due, done: done);
        }(),
    ];

const _priorityRank = {TaskPriority.high: 0, TaskPriority.medium: 1, TaskPriority.low: 2};

/// Not done first, then priority, time of day, manual order — same order as the server's day view.
int compareForDay(TaskItem a, TaskItem b, {int Function(TaskItem)? sortOrder}) {
  final byDone = (a.done ? 1 : 0) - (b.done ? 1 : 0);
  if (byDone != 0) return byDone;
  final byPriority = _priorityRank[a.priority]! - _priorityRank[b.priority]!;
  if (byPriority != 0) return byPriority;
  final byTime = (a.dueTime ?? '99:99').compareTo(b.dueTime ?? '99:99');
  if (byTime != 0) return byTime;
  return sortOrder == null ? 0 : sortOrder(a) - sortOrder(b);
}
