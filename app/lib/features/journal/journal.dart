import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:uuid/uuid.dart';

import '../../core/local/local_store.dart';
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

/// One entry per day, kept on the phone (works offline and without an account) and synced.
class JournalRepository {
  JournalRepository(this._store);

  final LocalStore _store;
  static const _uuid = Uuid();

  /// null when there is no entry for that day yet
  Future<JournalEntry?> get(String date) async {
    final row = _store.get(LocalTables.journal, date);
    return row == null ? null : JournalEntry.fromJson(row);
  }

  /// Newest first.
  Future<List<JournalEntry>> list(String from, String to) async {
    final rows = _store
        .all(LocalTables.journal)
        .where((r) => (r['date'] as String).compareTo(from) >= 0 && (r['date'] as String).compareTo(to) <= 0)
        .toList()
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return rows.map(JournalEntry.fromJson).toList();
  }

  /// Upsert (the editor autosaves while typing). Blank fields are stored as null.
  Future<JournalEntry> save(JournalEntry entry) async {
    String? clean(String? s) => (s?.trim().isEmpty ?? true) ? null : s;
    final existing = _store.get(LocalTables.journal, entry.date);
    final row = {
      'id': existing?['id'] ?? _uuid.v7(),
      'date': entry.date,
      'mood': entry.mood,
      'wins': clean(entry.wins),
      'improve': clean(entry.improve),
      'note': clean(entry.note),
    };
    await _store.put(LocalTables.journal, row);
    return JournalEntry.fromJson(row);
  }
}

final journalRepositoryProvider = Provider<JournalRepository>((ref) => JournalRepository(ref.watch(localStoreProvider)));

final journalEntryProvider = FutureProvider.autoDispose.family<JournalEntry?, String>((ref, date) {
  ref.watch(localTableProvider(LocalTables.journal));
  return ref.read(journalRepositoryProvider).get(date);
});

/// The last 90 days of entries for the history list.
final journalHistoryProvider = FutureProvider.autoDispose<List<JournalEntry>>((ref) {
  ref.watch(localTableProvider(LocalTables.journal));
  final today = DateTime.now();
  return ref.read(journalRepositoryProvider).list(Dates.ymd(Dates.addDays(today, -89)), Dates.ymd(today));
});
