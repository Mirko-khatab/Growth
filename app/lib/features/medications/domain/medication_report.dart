/// Shape of GET /v1/reports/medications (server/src/modules/reports/medication-report.ts).
class MedicationReport {
  const MedicationReport({
    required this.scheduled,
    required this.taken,
    required this.skipped,
    required this.missed,
    required this.adherence,
    required this.perfectDays,
    required this.medications,
    required this.days,
    required this.mostMissedTime,
  });

  final int scheduled;
  final int taken;
  final int skipped;
  final int missed;
  final double? adherence;
  final int perfectDays;
  final List<MedicationAdherence> medications;
  final List<({String date, int scheduled, int taken})> days;
  final String? mostMissedTime;

  factory MedicationReport.fromJson(Map<String, dynamic> json) => MedicationReport(
        scheduled: json['scheduled'] as int,
        taken: json['taken'] as int,
        skipped: json['skipped'] as int,
        missed: json['missed'] as int,
        adherence: (json['adherence'] as num?)?.toDouble(),
        perfectDays: json['perfectDays'] as int,
        medications: (json['medications'] as List<dynamic>)
            .map((e) => MedicationAdherence.fromJson(e as Map<String, dynamic>))
            .toList(),
        days: (json['days'] as List<dynamic>).map((e) {
          final m = e as Map<String, dynamic>;
          return (date: m['date'] as String, scheduled: m['scheduled'] as int, taken: m['taken'] as int);
        }).toList(),
        mostMissedTime: json['mostMissedTime'] as String?,
      );
}

class MedicationAdherence {
  const MedicationAdherence({
    required this.id,
    required this.name,
    required this.dose,
    required this.scheduled,
    required this.taken,
    required this.missed,
    required this.adherence,
  });

  final String id;
  final String name;
  final String? dose;
  final int scheduled;
  final int taken;
  final int missed;
  final double? adherence;

  factory MedicationAdherence.fromJson(Map<String, dynamic> json) => MedicationAdherence(
        id: json['id'] as String,
        name: json['name'] as String,
        dose: json['dose'] as String?,
        scheduled: json['scheduled'] as int,
        taken: json['taken'] as int,
        missed: json['missed'] as int,
        adherence: (json['adherence'] as num?)?.toDouble(),
      );
}
