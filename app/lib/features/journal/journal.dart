import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/dates.dart';

/// Model + repository + providers for the daily journal — small enough for one file.
class JournalEntry {
  const JournalEntry({required this.date, this.mood, this.wins, this.improve, this.note});

  final String date;

  /// 1..5
  final int? mood;
  final String? wins;
  final String? improve;
  final String? note;

  bool get isEmpty => mood == null && (wins?.isEmpty ?? true) && (improve?.isEmpty ?? true) && (note?.isEmpty ?? true);

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        date: json['date'] as String,
        mood: json['mood'] as int?,
        wins: json['wins'] as String?,
        improve: json['improve'] as String?,
        note: json['note'] as String?,
      );

  Map<String, dynamic> toJson() => {'mood': mood, 'wins': wins, 'improve': improve, 'note': note};
}

class JournalRepository {
  JournalRepository(this._api);

  final ApiClient _api;

  /// null when there is no entry for that day yet
  Future<JournalEntry?> get(String date) async {
    try {
      return JournalEntry.fromJson(await _api.get<Map<String, dynamic>>('/journal/$date'));
    } on ApiException catch (e) {
      if (e.code == ApiErrorCode.notFound) return null;
      rethrow;
    }
  }

  Future<List<JournalEntry>> list(String from, String to) async {
    final data = await _api.get<List<dynamic>>('/journal', query: {'from': from, 'to': to});
    return data.map((e) => JournalEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<JournalEntry> save(JournalEntry entry) async =>
      JournalEntry.fromJson(await _api.put<Map<String, dynamic>>('/journal/${entry.date}', body: entry.toJson()));
}

final journalRepositoryProvider = Provider<JournalRepository>((ref) => JournalRepository(ref.watch(apiClientProvider)));

final journalEntryProvider = FutureProvider.autoDispose.family<JournalEntry?, String>(
  (ref, date) => ref.read(journalRepositoryProvider).get(date),
);

/// The last 90 days of entries for the history list.
final journalHistoryProvider = FutureProvider.autoDispose<List<JournalEntry>>((ref) {
  final today = DateTime.now();
  return ref.read(journalRepositoryProvider).list(Dates.ymd(Dates.addDays(today, -89)), Dates.ymd(today));
});
