import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/local/local_store.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/local_dates.dart';
import '../domain/task.dart';
import '../domain/task_logic.dart';

/// Tasks live on the phone (works offline and without an account) and sync in the background.
/// Linked milestone goals are recomputed by the server when the completion syncs.
class TasksRepository {
  TasksRepository(this._store, {String Function()? today}) : _today = today ?? Dates.today;

  final LocalStore _store;
  final String Function() _today;
  static const _uuid = Uuid();

  Iterable<Map<String, dynamic>> get _rows => _store.all(LocalTables.tasks);

  Set<String> get _completions => _store.all(LocalTables.taskCompletions).map((c) => completionKey(c['taskId'] as String, c['date'] as String)).toSet();

  /// task ids that were ever completed (a one-off is done once, whatever the day)
  Set<String> get _everCompleted => _store.all(LocalTables.taskCompletions).map((c) => c['taskId'] as String).toSet();

  TaskItem _item(Map<String, dynamic> row, {bool done = false, bool overdue = false}) =>
      TaskItem.fromJson({...row, 'done': done, 'overdue': overdue});

  int _sortOrder(TaskItem t) => (_store.get(LocalTables.tasks, t.id)?['sortOrder'] as int?) ?? 0;

  /// Everything due on [date]; on today, unfinished one-offs from earlier days come along as overdue.
  Future<List<TaskItem>> day(String date) async {
    final isToday = date == _today();
    final completions = _completions;
    final everCompleted = _everCompleted;
    final tasks = <TaskItem>[];
    for (final row in _rows) {
      final t = _item(row);
      if (t.recurrence.isRecurring) {
        if (taskOccursOn(t, date)) tasks.add(_item(row, done: completions.contains(completionKey(t.id, date))));
      } else if (t.dueDate == date) {
        tasks.add(_item(row, done: everCompleted.contains(t.id)));
      } else if (isToday && t.dueDate != null && t.dueDate!.compareTo(date) < 0 && !everCompleted.contains(t.id)) {
        tasks.add(_item(row, overdue: true));
      }
    }
    return tasks..sort((a, b) => compareForDay(a, b, sortOrder: _sortOrder));
  }

  /// Undated, unfinished one-offs; newest first (ids are time-ordered UUIDv7).
  Future<List<TaskItem>> inbox() async {
    final everCompleted = _everCompleted;
    final rows = _rows
        .where((r) => r['dueDate'] == null && (r['recurrence'] as Map)['type'] == 'none' && !everCompleted.contains(r['id']))
        .toList()
      ..sort((a, b) {
        final byOrder = ((a['sortOrder'] as int?) ?? 0) - ((b['sortOrder'] as int?) ?? 0);
        return byOrder != 0 ? byOrder : (b['id'] as String).compareTo(a['id'] as String);
      });
    return rows.map(_item).toList();
  }

  /// Unfinished occurrences in [from, to] that have a time and a reminder, for scheduling notifications.
  List<({TaskItem task, String date})> withReminders(String from, String to) {
    final completions = _completions;
    final everCompleted = _everCompleted;
    final result = <({TaskItem task, String date})>[];
    final tasks = _rows.map(_item).where((t) => t.reminderMinutes != null && t.dueTime != null).toList();
    for (var date = from; LocalDates.daysBetween(date, to) >= 0; date = LocalDates.addDays(date, 1)) {
      for (final t in tasks) {
        if (!taskOccursOn(t, date)) continue;
        final done = t.recurrence.isRecurring ? completions.contains(completionKey(t.id, date)) : everCompleted.contains(t.id);
        if (!done) result.add((task: t, date: date));
      }
    }
    return result;
  }

  Future<List<DaySummary>> summary(String from, String to) async =>
      summarize(_rows.map(_item), _completions, from, to);

  Map<String, dynamic> _row(String id, TaskDraft draft, {int sortOrder = 0}) {
    final json = draft.toJson();
    return {'id': id, ...json, 'sortOrder': sortOrder};
  }

  void _validate(TaskDraft draft) {
    if (draft.recurrence.isRecurring && draft.dueDate == null) {
      throw ArgumentError('Recurring tasks need a start date');
    }
    if (draft.endDate != null && draft.dueDate != null && LocalDates.daysBetween(draft.dueDate!, draft.endDate!) < 0) {
      throw ArgumentError('End date is before the start date');
    }
  }

  Future<TaskItem> create(TaskDraft draft) async {
    _validate(draft);
    final row = _row(_uuid.v7(), draft);
    await _store.put(LocalTables.tasks, row);
    return _item(row);
  }

  Future<TaskItem> update(String id, TaskDraft draft) async {
    final existing = _store.get(LocalTables.tasks, id);
    if (existing == null) throw StateError('task not found');
    _validate(draft);
    final row = _row(id, draft, sortOrder: (existing['sortOrder'] as int?) ?? 0);
    await _store.put(LocalTables.tasks, row);
    return _item(row);
  }

  Future<void> delete(String id) => _store.delete(LocalTables.tasks, id);

  Future<CompletionResult> setDone(String id, String date, {required bool done}) async {
    final row = _store.get(LocalTables.tasks, id);
    if (row == null) throw StateError('task not found');
    final key = completionKey(id, date);
    if (done) {
      if (_store.get(LocalTables.taskCompletions, key) == null) {
        await _store.put(LocalTables.taskCompletions, {'id': _uuid.v7(), 'taskId': id, 'date': date});
      }
    } else {
      await _store.delete(LocalTables.taskCompletions, key);
      // a one-off may have been completed on another day (e.g. ticked off from the inbox)
      final task = _item(row);
      if (!task.recurrence.isRecurring) {
        for (final c in _store.all(LocalTables.taskCompletions).where((c) => c['taskId'] == id).toList()) {
          await _store.delete(LocalTables.taskCompletions, completionKey(id, c['date'] as String));
        }
      }
    }
    final task = _item(row, done: done);
    // milestone goals are recomputed on the server when this syncs; the goal screen refreshes then
    return (task: task, goalCompleted: false, goalId: task.goalId);
  }
}

final tasksRepositoryProvider = Provider<TasksRepository>((ref) => TasksRepository(ref.watch(localStoreProvider)));
