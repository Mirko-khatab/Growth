import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/dates.dart';
import '../../../core/local/local_store.dart';
import '../../goals/presentation/goals_providers.dart';
import '../data/tasks_repository.dart';
import '../domain/task.dart';

/// Rebuilds the caller when tasks or completions change, e.g. when a sync brings in another device's edits.
void _watchTaskTables(Ref ref) {
  ref
    ..watch(localTableProvider(LocalTables.tasks))
    ..watch(localTableProvider(LocalTables.taskCompletions));
}

/// The day shown in the Today planner.
final selectedDateProvider = StateProvider<DateTime>((ref) => Dates.dateOnly(DateTime.now()));

/// What a task row needs from the list that shows it (a day, or the inbox).
abstract interface class TaskListController {
  /// Optimistic toggle; returns true when a linked goal was just completed.
  Future<bool> toggle(TaskItem task);

  /// Removes a row locally, e.g. during the swipe-to-delete undo window.
  void hide(String id);

  /// Re-fetches from the server (undo).
  void reload();
}

/// List helpers shared by the day and inbox controllers. Riverpod doesn't export a common
/// base class for family / non-family notifiers, so the mixin just declares the `state` it uses.
mixin _TaskListState {
  AsyncValue<List<TaskItem>> get state;
  set state(AsyncValue<List<TaskItem>> value);

  List<TaskItem> get current => state.valueOrNull ?? const [];

  void put(TaskItem task) => state = AsyncData([for (final t in current) t.id == task.id ? task : t]);

  void hide(String id) => state = AsyncData(current.where((t) => t.id != id).toList());
}

/// Tasks for one day ("YYYY-MM-DD"). Auto-disposed when you move away from that day.
class DayTasksController extends AutoDisposeFamilyAsyncNotifier<List<TaskItem>, String>
    with _TaskListState
    implements TaskListController {
  @override
  Future<List<TaskItem>> build(String date) {
    _watchTaskTables(ref);
    return ref.read(tasksRepositoryProvider).day(date);
  }

  @override
  void reload() => ref.invalidateSelf();

  @override
  Future<bool> toggle(TaskItem task) async {
    put(task.copyWith(done: !task.done));
    try {
      return await ref.read(taskActionsProvider).setDone(task, arg, done: !task.done);
    } catch (_) {
      put(task);
      rethrow;
    }
  }
}

final dayTasksProvider =
    AsyncNotifierProvider.autoDispose.family<DayTasksController, List<TaskItem>, String>(DayTasksController.new);

/// Undated tasks. Completing one records it on today and removes it from the inbox.
class InboxController extends AutoDisposeAsyncNotifier<List<TaskItem>>
    with _TaskListState
    implements TaskListController {
  @override
  Future<List<TaskItem>> build() {
    _watchTaskTables(ref);
    return ref.read(tasksRepositoryProvider).inbox();
  }

  @override
  void reload() => ref.invalidateSelf();

  @override
  Future<bool> toggle(TaskItem task) async {
    final before = current;
    hide(task.id);
    try {
      return await ref.read(taskActionsProvider).setDone(task, Dates.today(), done: true);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }
}

final inboxProvider = AsyncNotifierProvider.autoDispose<InboxController, List<TaskItem>>(InboxController.new);

/// Per-day due/done counts for the week starting on the key date ("YYYY-MM-DD").
final weekSummaryProvider = FutureProvider.autoDispose.family<Map<String, DaySummary>, String>((ref, weekStart) async {
  _watchTaskTables(ref);
  final end = Dates.addDays(Dates.parseYmd(weekStart), 6);
  final days = await ref.read(tasksRepositoryProvider).summary(weekStart, Dates.ymd(end));
  return {for (final d in days) d.date: d};
});

/// All task writes, each with exactly the cache invalidation it needs.
class TaskActions {
  TaskActions(this._ref);

  final Ref _ref;

  TasksRepository get _repo => _ref.read(tasksRepositoryProvider);

  Future<TaskItem> create(TaskDraft draft) async {
    final task = await _repo.create(draft);
    _refreshLists(goalIds: {draft.goalId});
    return task;
  }

  Future<TaskItem> update(TaskItem original, TaskDraft draft) async {
    final task = await _repo.update(original.id, draft);
    _refreshLists(goalIds: {original.goalId, draft.goalId});
    return task;
  }

  Future<void> delete(TaskItem task) async {
    await _repo.delete(task.id);
    _refreshLists(goalIds: {task.goalId});
  }

  /// The lists update themselves optimistically; this only refreshes derived views.
  Future<bool> setDone(TaskItem task, String date, {required bool done}) async {
    final result = await _repo.setDone(task.id, date, done: done);
    _ref.invalidate(weekSummaryProvider);
    if (result.goalId != null) invalidateGoal(_ref, result.goalId!);
    return result.goalCompleted;
  }

  void _refreshLists({required Set<String?> goalIds}) {
    _ref
      ..invalidate(dayTasksProvider)
      ..invalidate(weekSummaryProvider)
      ..invalidate(inboxProvider);
    for (final id in goalIds.whereType<String>()) {
      invalidateGoal(_ref, id);
    }
  }
}

final taskActionsProvider = Provider<TaskActions>(TaskActions.new);
