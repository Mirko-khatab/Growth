import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_client.dart';
import '../domain/goal.dart';

typedef GoalUpdate = ({Goal goal, bool justCompleted});

class GoalsRepository {
  GoalsRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();

  Future<List<Goal>> list(GoalStatus status) async {
    final data = await _api.get<List<dynamic>>('/goals', query: {'status': status.name});
    return data.map((e) => Goal.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<GoalDetail> get(String id) async => GoalDetail.fromJson(await _api.get<Map<String, dynamic>>('/goals/$id'));

  Future<Goal> create(GoalDraft draft) async =>
      Goal.fromJson(await _api.post<Map<String, dynamic>>('/goals', body: {'id': _uuid.v7(), ...draft.toJson()}));

  Future<Goal> update(String id, Map<String, dynamic> patch) async =>
      Goal.fromJson(await _api.patch<Map<String, dynamic>>('/goals/$id', body: patch));

  Future<void> delete(String id) => _api.delete<void>('/goals/$id');

  Future<GoalUpdate> addEntry(String id, {required double value, String? date, String? note}) async =>
      _update(await _api.post<Map<String, dynamic>>(
        '/goals/$id/entries',
        body: {'id': _uuid.v7(), 'value': value, if (date != null) 'date': date, if (note != null) 'note': note},
      ));

  Future<GoalUpdate> removeEntry(String id, String entryId) async =>
      _update(await _api.delete<Map<String, dynamic>>('/goals/$id/entries/$entryId'));

  GoalUpdate _update(Map<String, dynamic> data) =>
      (goal: Goal.fromJson(data['goal'] as Map<String, dynamic>), justCompleted: data['justCompleted'] as bool);
}

final goalsRepositoryProvider = Provider<GoalsRepository>((ref) => GoalsRepository(ref.watch(apiClientProvider)));
