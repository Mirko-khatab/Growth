import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_controller.dart';
import '../data/goals_repository.dart';
import '../domain/goal.dart';

final goalsProvider = FutureProvider.autoDispose.family<List<Goal>, GoalStatus>((ref, status) async {
  final user = await ref.watch(authControllerProvider.future);
  if (user == null) return const [];
  return ref.read(goalsRepositoryProvider).list(status);
});

final goalDetailProvider = FutureProvider.autoDispose.family<GoalDetail, String>(
  (ref, id) => ref.read(goalsRepositoryProvider).get(id),
);

/// Refreshes every view of one goal (lists + its detail page).
void invalidateGoal(Ref ref, String id) {
  ref
    ..invalidate(goalsProvider)
    ..invalidate(goalDetailProvider(id));
}

class GoalActions {
  GoalActions(this._ref);

  final Ref _ref;

  GoalsRepository get _repo => _ref.read(goalsRepositoryProvider);

  Future<Goal> create(GoalDraft draft) async {
    final goal = await _repo.create(draft);
    _ref.invalidate(goalsProvider);
    return goal;
  }

  Future<Goal> update(String id, Map<String, dynamic> patch) async {
    final goal = await _repo.update(id, patch);
    invalidateGoal(_ref, id);
    return goal;
  }

  Future<void> delete(String id) async {
    await _repo.delete(id);
    _ref.invalidate(goalsProvider);
  }

  /// Returns true when this entry reached the target.
  Future<bool> addEntry(String id, double value, {String? note}) async {
    final result = await _repo.addEntry(id, value: value, note: note);
    invalidateGoal(_ref, id);
    return result.justCompleted;
  }

  Future<void> removeEntry(String id, String entryId) async {
    await _repo.removeEntry(id, entryId);
    invalidateGoal(_ref, id);
  }
}

final goalActionsProvider = Provider<GoalActions>(GoalActions.new);
