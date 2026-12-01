import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/local/local_store.dart';
import '../../../core/network/api_client.dart';
import '../domain/medication.dart';
import '../domain/medication_report.dart';

/// Medicines and the doses taken live on the phone (offline, no account needed) and sync in the background.
/// Only the adherence report is server-side (needs internet and an account).
class MedicationsRepository {
  MedicationsRepository(this._store, this._api, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final LocalStore _store;
  final ApiClient _api;
  final DateTime Function() _now;
  static const _uuid = Uuid();

  List<Medication> list({bool archived = false}) => [
        for (final r in _store.all(LocalTables.medications))
          if ((r['archived'] == true) == archived) Medication.fromJson(r),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Medication? get(String id) {
    final row = _store.get(LocalTables.medications, id);
    return row == null ? null : Medication.fromJson(row);
  }

  Future<Medication> create(MedicationDraft draft) async {
    final row = {'id': _uuid.v7(), ...draft.toJson(), 'archived': false};
    await _store.put(LocalTables.medications, row);
    return Medication.fromJson(row);
  }

  Future<Medication> update(String id, MedicationDraft draft) async {
    final existing = _store.get(LocalTables.medications, id);
    if (existing == null) throw StateError('medication not found');
    final row = {'id': id, ...draft.toJson(), 'archived': existing['archived'] == true};
    await _store.put(LocalTables.medications, row);
    return Medication.fromJson(row);
  }

  /// Stops reminders but keeps the history (for reports).
  Future<void> archive(String id, {bool archived = true}) async {
    final existing = _store.get(LocalTables.medications, id);
    if (existing == null) return;
    await _store.put(LocalTables.medications, {...existing, 'archived': archived});
  }

  Future<void> delete(String id) => _store.delete(LocalTables.medications, id);

  String _key(String medId, String date, String time) => '$medId|$date|$time';

  /// Every dose due on [date], in time order, with what was logged.
  List<Dose> dosesOn(String date) {
    final doses = <Dose>[];
    for (final m in list()) {
      if (!m.isDueOn(date)) continue;
      for (final time in m.times) {
        final log = _store.get(LocalTables.medicationLogs, _key(m.id, date, time));
        final status = switch (log?['status']) {
          'taken' => DoseStatus.taken,
          'skipped' => DoseStatus.skipped,
          _ => DoseStatus.pending,
        };
        final takenAt = log?['takenAt'] as String?;
        doses.add(Dose(
          medication: m,
          date: date,
          time: time,
          status: status,
          takenAt: takenAt == null ? null : DateTime.parse(takenAt).toLocal(),
        ));
      }
    }
    return doses..sort((a, b) => a.time.compareTo(b.time) != 0 ? a.time.compareTo(b.time) : a.medication.name.compareTo(b.medication.name));
  }

  /// Marks a dose taken / skipped, or back to not taken ([DoseStatus.pending]).
  Future<void> setDose(Dose dose, DoseStatus status) async {
    final key = _key(dose.medication.id, dose.date, dose.time);
    if (status == DoseStatus.pending) {
      await _store.delete(LocalTables.medicationLogs, key);
      return;
    }
    await _store.put(LocalTables.medicationLogs, {
      'id': _uuid.v7(),
      'medicationId': dose.medication.id,
      'date': dose.date,
      'time': dose.time,
      'status': status.name,
      'takenAt': status == DoseStatus.taken ? _now().toUtc().toIso8601String() : null,
    });
  }

  /// Adherence over [from, to] — server-side, from what has synced.
  Future<MedicationReport> report(String from, String to) async => MedicationReport.fromJson(
        await _api.get<Map<String, dynamic>>('/reports/medications', query: {'from': from, 'to': to}),
      );
}

final medicationsRepositoryProvider = Provider<MedicationsRepository>(
  (ref) => MedicationsRepository(ref.watch(localStoreProvider), ref.watch(apiClientProvider)),
);
