// enum values mirror the API's snake_case strings so `byName` maps them 1:1
// ignore_for_file: constant_identifier_names

enum Metric { weight_reps, reps, duration }

double? _d(Object? v) => (v as num?)?.toDouble();

class ExerciseInfo {
  const ExerciseInfo(
      {required this.id, required this.name, required this.muscle, required this.metric, required this.custom});

  final String id;
  final String name;

  /// chest | back | shoulders | legs | arms | core | full_body | cardio
  final String muscle;
  final Metric metric;
  final bool custom;

  factory ExerciseInfo.fromJson(Map<String, dynamic> json) => ExerciseInfo(
        id: json['id'] as String,
        name: json['name'] as String,
        muscle: json['muscle'] as String,
        metric: Metric.values.byName(json['metric'] as String),
        custom: json['custom'] as bool,
      );
}

class Target {
  const Target({
    required this.sets,
    required this.repMin,
    required this.repMax,
    required this.incrementKg,
    this.restSeconds,
    this.notes,
    this.planned = false,
  });

  final int sets;
  final int repMin;
  final int repMax;
  final double incrementKg;
  final int? restSeconds;
  final String? notes;
  final bool planned;

  factory Target.fromJson(Map<String, dynamic> json) => Target(
        sets: json['sets'] as int,
        repMin: json['repMin'] as int,
        repMax: json['repMax'] as int,
        incrementKg: _d(json['incrementKg']) ?? 2.5,
        restSeconds: json['restSeconds'] as int?,
        notes: json['notes'] as String?,
        planned: json['planned'] as bool? ?? false,
      );
}

enum SuggestionKind { first_time, increase, repeat, deload, more_reps, more_time }

class Suggestion {
  const Suggestion({required this.kind, this.weightKg, this.reps, this.durationSec, this.previousKg});

  final SuggestionKind kind;
  final double? weightKg;
  final int? reps;
  final int? durationSec;
  final double? previousKg;

  factory Suggestion.fromJson(Map<String, dynamic> json) => Suggestion(
        kind: SuggestionKind.values.byName(json['kind'] as String),
        weightKg: _d(json['weightKg']),
        reps: json['reps'] as int?,
        durationSec: json['durationSec'] as int?,
        previousKg: _d(json['previousKg']),
      );
}

class LoggedSet {
  const LoggedSet({
    required this.id,
    required this.exerciseId,
    required this.setIndex,
    this.weightKg,
    this.reps,
    this.durationSec,
    this.isWarmup = false,
    this.e1rmKg,
  });

  final String id;
  final String exerciseId;
  final int setIndex;
  final double? weightKg;
  final int? reps;
  final int? durationSec;
  final bool isWarmup;
  final double? e1rmKg;

  factory LoggedSet.fromJson(Map<String, dynamic> json) => LoggedSet(
        id: json['id'] as String? ?? '',
        exerciseId: json['exerciseId'] as String? ?? '',
        setIndex: json['setIndex'] as int? ?? 0,
        weightKg: _d(json['weightKg']),
        reps: json['reps'] as int?,
        durationSec: json['durationSec'] as int?,
        isWarmup: json['isWarmup'] as bool? ?? false,
        e1rmKg: _d(json['e1rmKg']),
      );

  Map<String, dynamic> toJson() => {
        'exerciseId': exerciseId,
        'setIndex': setIndex,
        'weightKg': weightKg,
        'reps': reps,
        'durationSec': durationSec,
        'isWarmup': isWarmup,
      };
}

class PastSession {
  const PastSession({required this.date, required this.sets});

  final String date;
  final List<LoggedSet> sets;

  factory PastSession.fromJson(Map<String, dynamic> json) => PastSession(
        date: json['date'] as String,
        sets: (json['sets'] as List<dynamic>).map((e) => LoggedSet.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

/// One exercise inside a workout (or today's plan): target, suggestion, last time, and logged sets.
class SessionExercise {
  const SessionExercise(
      {required this.exercise, required this.target, this.suggestion, this.previous, this.sets = const []});

  final ExerciseInfo exercise;
  final Target target;
  final Suggestion? suggestion;
  final PastSession? previous;
  final List<LoggedSet> sets;

  SessionExercise copyWith({List<LoggedSet>? sets}) => SessionExercise(
      exercise: exercise, target: target, suggestion: suggestion, previous: previous, sets: sets ?? this.sets);

  factory SessionExercise.fromJson(Map<String, dynamic> json) => SessionExercise(
        exercise: ExerciseInfo.fromJson(json['exercise'] as Map<String, dynamic>),
        target: Target.fromJson(json['target'] as Map<String, dynamic>),
        suggestion: json['suggestion'] == null ? null : Suggestion.fromJson(json['suggestion'] as Map<String, dynamic>),
        previous: json['previous'] == null ? null : PastSession.fromJson(json['previous'] as Map<String, dynamic>),
        sets: ((json['sets'] as List<dynamic>?) ?? const [])
            .map((e) => LoggedSet.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.name,
    required this.date,
    required this.startedAt,
    required this.endedAt,
    required this.volumeKg,
    required this.progressionLocked,
    required this.exercises,
  });

  final String id;
  final String name;
  final String date;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double volumeKg;
  final bool progressionLocked;
  final List<SessionExercise> exercises;

  bool get isFinished => endedAt != null;

  WorkoutSession copyWith({List<SessionExercise>? exercises, DateTime? endedAt}) => WorkoutSession(
        id: id,
        name: name,
        date: date,
        startedAt: startedAt,
        endedAt: endedAt ?? this.endedAt,
        volumeKg: volumeKg,
        progressionLocked: progressionLocked,
        exercises: exercises ?? this.exercises,
      );

  factory WorkoutSession.fromJson(Map<String, dynamic> json) => WorkoutSession(
        id: json['id'] as String,
        name: json['name'] as String,
        date: json['date'] as String,
        startedAt: DateTime.parse(json['startedAt'] as String).toLocal(),
        endedAt: json['endedAt'] == null ? null : DateTime.parse(json['endedAt'] as String).toLocal(),
        volumeKg: _d((json['stats'] as Map<String, dynamic>)['volumeKg']) ?? 0,
        progressionLocked: json['progressionLocked'] as bool,
        exercises: (json['exercises'] as List<dynamic>)
            .map((e) => SessionExercise.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class SessionSummary {
  const SessionSummary({
    required this.id,
    required this.name,
    required this.date,
    required this.durationMin,
    required this.exerciseCount,
    required this.volumeKg,
  });

  final String id;
  final String name;
  final String date;
  final int? durationMin;
  final int exerciseCount;
  final double volumeKg;

  factory SessionSummary.fromJson(Map<String, dynamic> json) => SessionSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        date: json['date'] as String,
        durationMin: json['durationMin'] as int?,
        exerciseCount: json['exerciseCount'] as int,
        volumeKg: _d((json['stats'] as Map<String, dynamic>)['volumeKg']) ?? 0,
      );
}

class TodayPlan {
  const TodayPlan(
      {this.programId, this.programName, this.dayId, this.dayName, this.days = const [], this.exercises = const []});

  final String? programId;
  final String? programName;
  final String? dayId;
  final String? dayName;
  final List<({String id, String name, int exerciseCount})> days;
  final List<SessionExercise> exercises;

  bool get hasProgram => programId != null;

  factory TodayPlan.fromJson(Map<String, dynamic> json) {
    final program = json['program'] as Map<String, dynamic>?;
    if (program == null) return const TodayPlan();
    final day = json['day'] as Map<String, dynamic>;
    return TodayPlan(
      programId: program['id'] as String,
      programName: program['name'] as String,
      dayId: day['id'] as String,
      dayName: day['name'] as String,
      days: (json['days'] as List<dynamic>).map((e) {
        final d = e as Map<String, dynamic>;
        return (id: d['id'] as String, name: d['name'] as String, exerciseCount: d['exerciseCount'] as int);
      }).toList(),
      exercises:
          (json['exercises'] as List<dynamic>).map((e) => SessionExercise.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}

class ExerciseHistory {
  const ExerciseHistory({
    required this.exercise,
    required this.bestE1rmKg,
    required this.heaviestKg,
    required this.suggestion,
    required this.progressionLocked,
    required this.sessions,
  });

  final ExerciseInfo exercise;
  final double? bestE1rmKg;
  final double? heaviestKg;
  final Suggestion? suggestion;
  final bool progressionLocked;
  final List<({String date, List<LoggedSet> sets, double? bestE1rmKg, double volumeKg})> sessions;

  factory ExerciseHistory.fromJson(Map<String, dynamic> json) {
    final records = json['records'] as Map<String, dynamic>;
    return ExerciseHistory(
      exercise: ExerciseInfo.fromJson(json['exercise'] as Map<String, dynamic>),
      bestE1rmKg: _d(records['bestE1rmKg']),
      heaviestKg: _d(records['heaviestKg']),
      suggestion: json['suggestion'] == null ? null : Suggestion.fromJson(json['suggestion'] as Map<String, dynamic>),
      progressionLocked: json['progressionLocked'] as bool,
      sessions: (json['sessions'] as List<dynamic>).map((e) {
        final s = e as Map<String, dynamic>;
        final stats = s['stats'] as Map<String, dynamic>;
        return (
          date: s['date'] as String,
          sets: (s['sets'] as List<dynamic>).map((x) => LoggedSet.fromJson(x as Map<String, dynamic>)).toList(),
          bestE1rmKg: _d(stats['bestE1rmKg']),
          volumeKg: _d(stats['volumeKg']) ?? 0,
        );
      }).toList(),
    );
  }
}

// ─────────── the coach's plan ───────────

class PlannedExercise {
  PlannedExercise(
      {required this.exercise,
      this.sets = 3,
      this.repMin = 8,
      this.repMax = 12,
      this.restSeconds,
      this.incrementKg,
      this.notes});

  ExerciseInfo exercise;
  int sets;
  int repMin;
  int repMax;
  int? restSeconds;
  double? incrementKg;
  String? notes;

  factory PlannedExercise.fromJson(Map<String, dynamic> json) => PlannedExercise(
        exercise: ExerciseInfo.fromJson(json['exercise'] as Map<String, dynamic>),
        sets: json['sets'] as int,
        repMin: json['repMin'] as int,
        repMax: json['repMax'] as int,
        restSeconds: json['restSeconds'] as int?,
        incrementKg: _d(json['incrementKg']),
        notes: json['notes'] as String?,
      );

  PlannedExercise copy() => PlannedExercise(
        exercise: exercise,
        sets: sets,
        repMin: repMin,
        repMax: repMax,
        restSeconds: restSeconds,
        incrementKg: incrementKg,
        notes: notes,
      );

  Map<String, dynamic> toJson() => {
        'exerciseId': exercise.id,
        'sets': sets,
        'repMin': repMin,
        'repMax': repMax,
        'restSeconds': restSeconds,
        'incrementKg': incrementKg,
        'notes': notes,
      };
}

class ProgramDay {
  ProgramDay({this.id, required this.name, List<PlannedExercise>? exercises}) : exercises = exercises ?? [];

  /// null for a day that hasn't been saved yet
  final String? id;
  String name;
  final List<PlannedExercise> exercises;

  factory ProgramDay.fromJson(Map<String, dynamic> json) => ProgramDay(
        id: json['id'] as String,
        name: json['name'] as String,
        exercises: (json['exercises'] as List<dynamic>)
            .map((e) => PlannedExercise.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  ProgramDay copy() => ProgramDay(id: id, name: name, exercises: [for (final e in exercises) e.copy()]);

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
        'exercises': [for (final e in exercises) e.toJson()]
      };
}

/// Mutable while editing; serialized whole for POST / PUT.
class Program {
  Program({this.id, this.name = '', this.notes, this.active = false, List<ProgramDay>? days}) : days = days ?? [];

  final String? id;
  String name;
  String? notes;
  bool active;
  final List<ProgramDay> days;

  factory Program.fromJson(Map<String, dynamic> json) => Program(
        id: json['id'] as String,
        name: json['name'] as String,
        notes: json['notes'] as String?,
        active: json['active'] as bool,
        days: (json['days'] as List<dynamic>).map((e) => ProgramDay.fromJson(e as Map<String, dynamic>)).toList(),
      );

  /// Deep copy for editing, so cancelling leaves cached data untouched.
  Program copy() => Program(id: id, name: name, notes: notes, active: active, days: [for (final d in days) d.copy()]);

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
        'days': [for (final d in days) d.toJson()],
      };
}
