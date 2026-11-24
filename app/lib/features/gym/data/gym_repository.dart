import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_client.dart';
import '../domain/gym_models.dart';

typedef SetResult = ({LoggedSet set, bool prWeight, bool prE1rm});

class GymRepository {
  GymRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();
  static const _base = '/gym';

  /// Client-side ids make set logging safe to retry on a bad gym connection.
  static String newId() => _uuid.v7();

  Future<TodayPlan> today() async => TodayPlan.fromJson(await _api.get<Map<String, dynamic>>('$_base/today'));

  Future<List<ExerciseInfo>> exercises() async => (await _api.get<List<dynamic>>('$_base/exercises'))
      .map((e) => ExerciseInfo.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<ExerciseInfo> createExercise({required String name, required String muscle, required Metric metric}) async =>
      ExerciseInfo.fromJson(await _api.post<Map<String, dynamic>>(
        '$_base/exercises',
        body: {'id': newId(), 'name': name, 'muscle': muscle, 'metric': metric.name},
      ));

  Future<ExerciseHistory> exerciseHistory(String id) async =>
      ExerciseHistory.fromJson(await _api.get<Map<String, dynamic>>('$_base/exercises/$id/history'));

  // ── programs ──
  Future<List<Program>> programs() async => (await _api.get<List<dynamic>>('$_base/programs'))
      .map((e) => Program.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<Program> saveProgram(Program p) async => Program.fromJson(p.id == null
      ? await _api.post<Map<String, dynamic>>('$_base/programs', body: p.toJson())
      : await _api.put<Map<String, dynamic>>('$_base/programs/${p.id}', body: p.toJson()));

  Future<void> activateProgram(String id) => _api.post<void>('$_base/programs/$id/activate');

  Future<void> deleteProgram(String id) => _api.delete<void>('$_base/programs/$id');

  // ── sessions ──
  Future<WorkoutSession> startSession({String? programDayId}) async => WorkoutSession.fromJson(
        await _api.post<Map<String, dynamic>>('$_base/sessions', body: {'id': newId(), 'programDayId': programDayId}),
      );

  Future<WorkoutSession> session(String id) async =>
      WorkoutSession.fromJson(await _api.get<Map<String, dynamic>>('$_base/sessions/$id'));

  Future<({List<SessionSummary> items, String? nextCursor})> sessions({String? cursor}) async {
    final data = await _api.get<Map<String, dynamic>>('$_base/sessions', query: {if (cursor != null) 'cursor': cursor});
    return (
      items: (data['items'] as List<dynamic>).map((e) => SessionSummary.fromJson(e as Map<String, dynamic>)).toList(),
      nextCursor: data['nextCursor'] as String?,
    );
  }

  Future<WorkoutSession> finishSession(String id) async =>
      WorkoutSession.fromJson(await _api.patch<Map<String, dynamic>>('$_base/sessions/$id', body: {'finish': true}));

  Future<void> deleteSession(String id) => _api.delete<void>('$_base/sessions/$id');

  Future<SetResult> logSet(String sessionId, LoggedSet set) async {
    final data = await _api.put<Map<String, dynamic>>('$_base/sessions/$sessionId/sets/${set.id}', body: set.toJson());
    final pr = data['pr'] as Map<String, dynamic>;
    return (
      set: LoggedSet.fromJson(data['set'] as Map<String, dynamic>),
      prWeight: pr['weight'] as bool,
      prE1rm: pr['e1rm'] as bool,
    );
  }

  Future<void> deleteSet(String sessionId, String setId) => _api.delete<void>('$_base/sessions/$sessionId/sets/$setId');
}

final gymRepositoryProvider = Provider<GymRepository>((ref) => GymRepository(ref.watch(apiClientProvider)));
