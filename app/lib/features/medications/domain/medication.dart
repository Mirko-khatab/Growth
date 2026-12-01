import '../../../core/utils/local_dates.dart';

/// A medicine taken on a schedule: one or more times a day, every day or on chosen weekdays.
class Medication {
  const Medication({
    required this.id,
    required this.name,
    required this.dose,
    required this.times,
    required this.days,
    required this.startDate,
    required this.endDate,
    required this.notes,
    required this.color,
    required this.archived,
  });

  final String id;
  final String name;

  /// free text: "500 mg", "2 drops"
  final String? dose;

  /// "HH:mm", sorted
  final List<String> times;

  /// ISO weekdays 1..7; empty = every day
  final List<int> days;
  final String startDate;
  final String? endDate;
  final String? notes;
  final String color;
  final bool archived;

  /// Is a dose due on [date] ("YYYY-MM-DD")? Mirrors the server's medication report.
  bool isDueOn(String date) {
    if (archived) return false;
    if (LocalDates.daysBetween(startDate, date) < 0) return false;
    if (endDate != null && LocalDates.daysBetween(date, endDate!) < 0) return false;
    return days.isEmpty || days.contains(LocalDates.isoWeekday(date));
  }

  String get label => dose == null || dose!.isEmpty ? name : '$name · $dose';

  factory Medication.fromJson(Map<String, dynamic> json) => Medication(
        id: json['id'] as String,
        name: json['name'] as String,
        dose: json['dose'] as String?,
        times: ((json['times'] as List<dynamic>?) ?? const []).cast<String>(),
        days: ((json['days'] as List<dynamic>?) ?? const []).cast<int>(),
        startDate: json['startDate'] as String,
        endDate: json['endDate'] as String?,
        notes: json['notes'] as String?,
        color: json['color'] as String? ?? '#46BEBC',
        archived: json['archived'] == true,
      );
}

/// What the editor produces.
class MedicationDraft {
  MedicationDraft({
    this.name = '',
    this.dose,
    List<String>? times,
    List<int>? days,
    String? startDate,
    this.endDate,
    this.notes,
    this.color = '#46BEBC',
  })  : times = times ?? ['08:00'],
        days = days ?? [],
        startDate = startDate ?? LocalDates.of(DateTime.now());

  factory MedicationDraft.from(Medication m) => MedicationDraft(
        name: m.name,
        dose: m.dose,
        times: [...m.times],
        days: [...m.days],
        startDate: m.startDate,
        endDate: m.endDate,
        notes: m.notes,
        color: m.color,
      );

  String name;
  String? dose;
  List<String> times;
  List<int> days;
  String startDate;
  String? endDate;
  String? notes;
  String color;

  Map<String, dynamic> toJson() {
    String? clean(String? s) => (s?.trim().isEmpty ?? true) ? null : s!.trim();
    return {
      'name': name.trim(),
      'dose': clean(dose),
      'times': (times.toSet().toList()..sort()),
      'days': (days.toSet().toList()..sort()),
      'startDate': startDate,
      'endDate': endDate,
      'notes': clean(notes),
      'color': color,
    };
  }
}

enum DoseStatus { pending, taken, skipped }

/// One scheduled dose on a given day.
class Dose {
  const Dose({required this.medication, required this.date, required this.time, required this.status, this.takenAt});

  final Medication medication;
  final String date;

  /// "HH:mm"
  final String time;
  final DoseStatus status;
  final DateTime? takenAt;

  /// pending and its time has passed (for "overdue" styling)
  bool isLate(DateTime now) =>
      status == DoseStatus.pending &&
      (LocalDates.daysBetween(date, LocalDates.of(now)) > 0 ||
          (date == LocalDates.of(now) && time.compareTo(_hhmm(now)) < 0));

  static String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
