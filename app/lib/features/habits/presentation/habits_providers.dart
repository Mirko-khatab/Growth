import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/locale_controller.dart';
import '../../../core/utils/dates.dart';
import '../../../core/local/local_store.dart';
import '../data/habits_repository.dart';
import '../domain/habit.dart';
import '../domain/relapse.dart';

/// Source of truth for the user's active habits. Mutations update the list in place
/// so every screen (Today, Habits, detail) stays in sync without refetching.
class HabitsController extends AsyncNotifier<List<Habit>> {
  HabitsRepository get _repo => ref.read(habitsRepositoryProvider);

  @override
  Future<List<Habit>> build() {
    // habits live on the phone; recompute when a sync brings in changes from another device
    for (final t in const [LocalTables.habits, LocalTables.habitLogs, LocalTables.relapses]) {
      ref.watch(localTableProvider(t));
    }
    return _repo.list();
  }

  List<Habit> get _current => state.valueOrNull ?? const [];

  void _replace(Habit habit) {
    state = AsyncData([for (final h in _current) h.id == habit.id ? habit : h]);
  }

  Future<Habit> create(HabitDraft draft) async {
    final habit = await _repo.create(draft);
    state = AsyncData([..._current, habit]);
    return habit;
  }

  Future<Habit> save(String id, HabitDraft draft) async {
    final habit = await _repo.update(id, draft);
    _replace(habit);
    return habit;
  }

  Future<void> archive(String id) async {
    await _repo.archive(id);
    state = AsyncData(_current.where((h) => h.id != id).toList());
  }

  Future<void> delete(String id) async {
    final previous = _current;
    state = AsyncData(previous.where((h) => h.id != id).toList());
    try {
      await _repo.delete(id);
    } catch (_) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  /// Optimistic check-in: the flame lights up instantly, the server confirms the real numbers.
  /// Returns the milestone reached (for the celebration), or null.
  Future<int?> checkIn(Habit habit, {String status = 'done', String? date}) async {
    final day = date ?? Dates.today();
    final isToday = day == Dates.today();
    if (isToday) _replace(habit.copyWith(stats: habit.stats.optimisticCheckIn(status)));
    try {
      final result = await _repo.setLog(habit.id, day, status);
      _replace(result.habit);
      return result.celebrate;
    } catch (_) {
      _replace(habit);
      rethrow;
    }
  }

  Future<void> undoCheckIn(Habit habit, {String? date}) async {
    _replace(await _repo.clearLog(habit.id, date ?? Dates.today()));
  }

  Future<Relapse> addRelapse(Habit habit, RelapseDraft draft) async {
    final result = await _repo.addRelapse(habit.id, draft);
    _replace(result.habit);
    return result.relapse;
  }

  Future<void> removeRelapse(Habit habit, String relapseId) async {
    _replace(await _repo.removeRelapse(habit.id, relapseId));
  }
}

final habitsControllerProvider = AsyncNotifierProvider<HabitsController, List<Habit>>(HabitsController.new);

/// A single habit from the shared list (null while loading or after deletion).
final habitProvider = Provider.family<Habit?, String>((ref, id) {
  return ref.watch(habitsControllerProvider).valueOrNull?.where((h) => h.id == id).firstOrNull;
});

/// Month grid for the history calendar. Re-fetches whenever the habit changes (check-in, slip).
final habitCalendarProvider =
    FutureProvider.autoDispose.family<List<CalendarDay>, (String, DateTime)>((ref, key) async {
  final (id, month) = key;
  ref.watch(habitProvider(id));
  return ref.read(habitsRepositoryProvider).calendar(
        id,
        Dates.ymd(Dates.firstOfMonth(month)),
        Dates.ymd(Dates.lastOfMonth(month)),
      );
});

final habitRelapsesProvider = FutureProvider.autoDispose.family<List<Relapse>, String>((ref, id) async {
  ref.watch(habitProvider(id));
  return ref.read(habitsRepositoryProvider).relapses(id);
});

/// Relapse report for one habit, or across all habits when the id is null.
final relapseReportProvider = FutureProvider.autoDispose.family<RelapseReport, String?>((ref, habitId) async {
  if (habitId != null) ref.watch(habitProvider(habitId));
  ref.watch(effectiveLocaleProvider);
  return ref.read(habitsRepositoryProvider).relapseReport(habitId: habitId);
});

class RelapseReasonsController extends AsyncNotifier<List<RelapseReason>> {
  @override
  Future<List<RelapseReason>> build() async {
    ref
      ..watch(effectiveLocaleProvider)
      ..watch(localTableProvider(LocalTables.relapseReasons));
    return ref.read(habitsRepositoryProvider).reasons();
  }

  Future<RelapseReason> add(String name) async {
    final reason = await ref.read(habitsRepositoryProvider).addReason(name);
    state = AsyncData([...state.valueOrNull ?? const [], reason]);
    return reason;
  }
}

final relapseReasonsProvider =
    AsyncNotifierProvider<RelapseReasonsController, List<RelapseReason>>(RelapseReasonsController.new);
