import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_client.dart';
import '../domain/habit.dart';
import '../domain/relapse.dart';

typedef CheckInResult = ({Habit habit, int? celebrate});

class HabitsRepository {
  HabitsRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();

  Future<List<Habit>> list({bool archived = false}) async {
    final data = await _api.get<List<dynamic>>('/habits', query: {'archived': '$archived'});
    return data.map((e) => Habit.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// The id is generated here (UUIDv7) so creation can later be queued offline.
  Future<Habit> create(HabitDraft draft) async => Habit.fromJson(
        await _api.post<Map<String, dynamic>>('/habits', body: {'id': _uuid.v7(), ...draft.toJson()}),
      );

  Future<Habit> update(String id, Map<String, dynamic> patch) async =>
      Habit.fromJson(await _api.patch<Map<String, dynamic>>('/habits/$id', body: patch));

  Future<void> delete(String id) => _api.delete<void>('/habits/$id');

  Future<CheckInResult> setLog(String id, String date, String status) async {
    final data = await _api.put<Map<String, dynamic>>('/habits/$id/logs/$date', body: {'status': status});
    return (habit: Habit.fromJson(data['habit'] as Map<String, dynamic>), celebrate: data['celebrate'] as int?);
  }

  Future<Habit> clearLog(String id, String date) async =>
      Habit.fromJson(await _api.delete<Map<String, dynamic>>('/habits/$id/logs/$date'));

  Future<List<CalendarDay>> calendar(String id, String from, String to) async {
    final data = await _api.get<Map<String, dynamic>>('/habits/$id/calendar', query: {'from': from, 'to': to});
    return (data['days'] as List<dynamic>).map((e) => CalendarDay.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Relapse>> relapses(String id, {int limit = 30}) async {
    final data = await _api.get<List<dynamic>>('/habits/$id/relapses', query: {'limit': '$limit'});
    return data.map((e) => Relapse.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<({Relapse relapse, Habit habit})> addRelapse(String id, RelapseDraft draft) async {
    final data =
        await _api.post<Map<String, dynamic>>('/habits/$id/relapses', body: {'id': _uuid.v7(), ...draft.toJson()});
    return (
      relapse: Relapse.fromJson(data['relapse'] as Map<String, dynamic>),
      habit: Habit.fromJson(data['habit'] as Map<String, dynamic>),
    );
  }

  Future<Habit> removeRelapse(String id, String relapseId) async =>
      Habit.fromJson(await _api.delete<Map<String, dynamic>>('/habits/$id/relapses/$relapseId'));

  Future<List<RelapseReason>> reasons() async {
    final data = await _api.get<List<dynamic>>('/relapse-reasons');
    return data.map((e) => RelapseReason.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<RelapseReason> addReason(String name) async => RelapseReason.fromJson(
        await _api.post<Map<String, dynamic>>('/relapse-reasons', body: {'id': _uuid.v7(), 'name': name}),
      );

  Future<RelapseReport> relapseReport({String? habitId}) async => RelapseReport.fromJson(
        await _api.get<Map<String, dynamic>>('/reports/relapses', query: {if (habitId != null) 'habitId': habitId}),
      );

  Future<List<({String text, String audience})>> quotes() async {
    final data = await _api.get<List<dynamic>>('/motivation/quotes');
    return data.map((e) {
      final m = e as Map<String, dynamic>;
      return (text: m['text'] as String, audience: m['audience'] as String);
    }).toList();
  }
}

final habitsRepositoryProvider = Provider<HabitsRepository>((ref) => HabitsRepository(ref.watch(apiClientProvider)));
