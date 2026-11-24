import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/locale_controller.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/gym_repository.dart';
import '../domain/gym_models.dart';

final gymTodayProvider = FutureProvider.autoDispose<TodayPlan>((ref) async {
  await ref.watch(authControllerProvider.future);
  ref.watch(effectiveLocaleProvider); // exercise names are localized server-side
  return ref.read(gymRepositoryProvider).today();
});

final programsProvider = FutureProvider.autoDispose<List<Program>>((ref) {
  ref.watch(effectiveLocaleProvider);
  return ref.read(gymRepositoryProvider).programs();
});

final exerciseLibraryProvider = FutureProvider<List<ExerciseInfo>>((ref) async {
  await ref.watch(authControllerProvider.future);
  ref.watch(effectiveLocaleProvider);
  return ref.read(gymRepositoryProvider).exercises();
});

final exerciseHistoryProvider = FutureProvider.autoDispose.family<ExerciseHistory, String>(
  (ref, id) => ref.read(gymRepositoryProvider).exerciseHistory(id),
);

/// Recent workouts, paged by cursor.
class SessionsController extends AutoDisposeAsyncNotifier<List<SessionSummary>> {
  String? _cursor;
  bool _busy = false;

  bool get hasMore => _cursor != null;

  @override
  Future<List<SessionSummary>> build() async {
    final page = await ref.read(gymRepositoryProvider).sessions();
    _cursor = page.nextCursor;
    return page.items;
  }

  Future<void> loadMore() async {
    if (_busy || _cursor == null) return;
    _busy = true;
    try {
      final page = await ref.read(gymRepositoryProvider).sessions(cursor: _cursor);
      _cursor = page.nextCursor;
      state = AsyncData([...state.valueOrNull ?? const [], ...page.items]);
    } finally {
      _busy = false;
    }
  }
}

final sessionsProvider =
    AsyncNotifierProvider.autoDispose<SessionsController, List<SessionSummary>>(SessionsController.new);

/// A live workout. Sets appear instantly (optimistic) and are confirmed by the server,
/// which also says whether the set was a personal record.
class WorkoutController extends AutoDisposeFamilyAsyncNotifier<WorkoutSession, String> {
  GymRepository get _repo => ref.read(gymRepositoryProvider);

  @override
  Future<WorkoutSession> build(String sessionId) => _repo.session(sessionId);

  WorkoutSession get _current => state.requireValue;

  void _replaceSets(String exerciseId, List<LoggedSet> Function(List<LoggedSet>) update) {
    state = AsyncData(_current.copyWith(
      exercises: [
        for (final e in _current.exercises) e.exercise.id == exerciseId ? e.copyWith(sets: update(e.sets)) : e
      ],
    ));
  }

  /// Adds an exercise that isn't in today's plan (it shows up once a set is logged).
  void addExercise(ExerciseInfo exercise, Target target) {
    if (_current.exercises.any((e) => e.exercise.id == exercise.id)) return;
    state = AsyncData(
        _current.copyWith(exercises: [..._current.exercises, SessionExercise(exercise: exercise, target: target)]));
  }

  Future<SetResult> logSet(LoggedSet set) async {
    List<LoggedSet> upsert(List<LoggedSet> sets) {
      final i = sets.indexWhere((s) => s.id == set.id);
      return i < 0 ? [...sets, set] : ([...sets]..[i] = set);
    }

    final before = _current;
    _replaceSets(set.exerciseId, upsert);
    try {
      final result = await _repo.logSet(_current.id, set);
      _replaceSets(set.exerciseId, (sets) => [for (final s in sets) s.id == set.id ? result.set : s]);
      if (result.prWeight || result.prE1rm) ref.invalidate(exerciseHistoryProvider(set.exerciseId));
      return result;
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> deleteSet(LoggedSet set) async {
    final before = _current;
    _replaceSets(set.exerciseId, (sets) => sets.where((s) => s.id != set.id).toList());
    try {
      await _repo.deleteSet(_current.id, set.id);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> finish() async {
    state = AsyncData(await _repo.finishSession(_current.id));
    ref
      ..invalidate(sessionsProvider)
      ..invalidate(gymTodayProvider);
  }
}

final workoutProvider =
    AsyncNotifierProvider.autoDispose.family<WorkoutController, WorkoutSession, String>(WorkoutController.new);

/// Plan & library writes, with their cache invalidation.
class GymActions {
  GymActions(this._ref);

  final Ref _ref;

  GymRepository get _repo => _ref.read(gymRepositoryProvider);

  Future<WorkoutSession> startSession({String? programDayId}) async {
    final session = await _repo.startSession(programDayId: programDayId);
    _ref.invalidate(sessionsProvider);
    return session;
  }

  Future<void> deleteSession(String id) async {
    await _repo.deleteSession(id);
    _ref
      ..invalidate(sessionsProvider)
      ..invalidate(gymTodayProvider);
  }

  Future<Program> saveProgram(Program program) async {
    final saved = await _repo.saveProgram(program);
    _ref
      ..invalidate(programsProvider)
      ..invalidate(gymTodayProvider);
    return saved;
  }

  Future<void> activateProgram(String id) async {
    await _repo.activateProgram(id);
    _ref
      ..invalidate(programsProvider)
      ..invalidate(gymTodayProvider);
  }

  Future<void> deleteProgram(String id) async {
    await _repo.deleteProgram(id);
    _ref
      ..invalidate(programsProvider)
      ..invalidate(gymTodayProvider);
  }

  Future<ExerciseInfo> createExercise({required String name, required String muscle, required Metric metric}) async {
    final exercise = await _repo.createExercise(name: name, muscle: muscle, metric: metric);
    _ref.invalidate(exerciseLibraryProvider);
    return exercise;
  }
}

final gymActionsProvider = Provider<GymActions>(GymActions.new);
