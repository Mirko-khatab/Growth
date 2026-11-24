import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_client.dart';
import '../domain/task.dart';

class TasksRepository {
  TasksRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();

  List<TaskItem> _list(List<dynamic> data) => data.map((e) => TaskItem.fromJson(e as Map<String, dynamic>)).toList();

  Future<List<TaskItem>> day(String date) async {
    final data = await _api.get<Map<String, dynamic>>('/tasks/day', query: {'date': date});
    return _list(data['tasks'] as List<dynamic>);
  }

  Future<List<TaskItem>> inbox() async => _list(await _api.get<List<dynamic>>('/tasks/inbox'));

  Future<List<DaySummary>> summary(String from, String to) async {
    final data = await _api.get<Map<String, dynamic>>('/tasks/summary', query: {'from': from, 'to': to});
    return (data['days'] as List<dynamic>).map((e) => DaySummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<TaskItem> create(TaskDraft draft) async =>
      TaskItem.fromJson(await _api.post<Map<String, dynamic>>('/tasks', body: {'id': _uuid.v7(), ...draft.toJson()}));

  Future<TaskItem> update(String id, TaskDraft draft) async =>
      TaskItem.fromJson(await _api.patch<Map<String, dynamic>>('/tasks/$id', body: draft.toJson()));

  Future<void> delete(String id) => _api.delete<void>('/tasks/$id');

  Future<CompletionResult> setDone(String id, String date, {required bool done}) async {
    final path = '/tasks/$id/completions/$date';
    final data = done ? await _api.put<Map<String, dynamic>>(path) : await _api.delete<Map<String, dynamic>>(path);
    return (
      task: TaskItem.fromJson(data['task'] as Map<String, dynamic>),
      goalCompleted: data['goalCompleted'] as bool? ?? false,
      goalId: (data['goal'] as Map<String, dynamic>?)?['id'] as String?,
    );
  }
}

final tasksRepositoryProvider = Provider<TasksRepository>((ref) => TasksRepository(ref.watch(apiClientProvider)));
