import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local/local_store.dart';
import '../data/medications_repository.dart';
import '../domain/medication.dart';
import '../domain/medication_report.dart';

void _watchMedicationTables(Ref ref) {
  ref
    ..watch(localTableProvider(LocalTables.medications))
    ..watch(localTableProvider(LocalTables.medicationLogs));
}

/// Active medicines (recomputed on local edits and on sync).
final medicationsProvider = Provider<List<Medication>>((ref) {
  _watchMedicationTables(ref);
  return ref.watch(medicationsRepositoryProvider).list();
});

final archivedMedicationsProvider = Provider<List<Medication>>((ref) {
  _watchMedicationTables(ref);
  return ref.watch(medicationsRepositoryProvider).list(archived: true);
});

/// Doses due on a day ("YYYY-MM-DD") with what was logged.
final dosesProvider = Provider.family<List<Dose>, String>((ref, date) {
  _watchMedicationTables(ref);
  return ref.watch(medicationsRepositoryProvider).dosesOn(date);
});

final medicationReportProvider =
    FutureProvider.autoDispose.family<MedicationReport, (String, String)>((ref, range) {
  return ref.read(medicationsRepositoryProvider).report(range.$1, range.$2);
});
