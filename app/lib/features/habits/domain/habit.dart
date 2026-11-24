import '../../../core/utils/money.dart';

enum HabitKind { build, quit }

enum ScheduleType { daily, weekdays, weekly }

class Schedule {
  const Schedule.daily()
      : type = ScheduleType.daily,
        days = const [],
        timesPerWeek = null;
  const Schedule.weekdays(this.days)
      : type = ScheduleType.weekdays,
        timesPerWeek = null;
  const Schedule.weekly(int times)
      : type = ScheduleType.weekly,
        days = const [],
        timesPerWeek = times;

  final ScheduleType type;

  /// ISO weekdays 1 (Mon) … 7 (Sun)
  final List<int> days;
  final int? timesPerWeek;

  bool includes(DateTime date) => type != ScheduleType.weekdays || days.contains(date.weekday);

  factory Schedule.fromJson(Map<String, dynamic> json) => switch (json['type']) {
        'weekdays' => Schedule.weekdays((json['days'] as List<dynamic>).cast<int>()),
        'weekly' => Schedule.weekly(json['timesPerWeek'] as int),
        _ => const Schedule.daily(),
      };

  Map<String, dynamic> toJson() => switch (type) {
        ScheduleType.daily => {'type': 'daily'},
        ScheduleType.weekdays => {'type': 'weekdays', 'days': days},
        ScheduleType.weekly => {'type': 'weekly', 'timesPerWeek': timesPerWeek},
      };
}

class HabitStats {
  const HabitStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.streakUnit,
    required this.todayStatus,
    required this.nextMilestone,
    required this.successRate30d,
    this.cleanSince,
    this.totalCleanDays,
    this.relapseCount,
    this.savedMoney,
    this.savedMinutes,
  });

  final int currentStreak;
  final int bestStreak;

  /// "days" | "weeks"
  final String streakUnit;

  /// build: done | skipped | pending | not_scheduled — quit: clean | relapse
  final String todayStatus;
  final int? nextMilestone;
  final double? successRate30d;

  // quit habits
  final DateTime? cleanSince;
  final int? totalCleanDays;
  final int? relapseCount;
  final Money? savedMoney;
  final int? savedMinutes;

  bool get isDoneToday => todayStatus == 'done';
  bool get isHandledToday => todayStatus == 'done' || todayStatus == 'skipped' || todayStatus == 'not_scheduled';

  factory HabitStats.fromJson(Map<String, dynamic> json) {
    final saved = json['saved'] as Map<String, dynamic>?;
    return HabitStats(
      currentStreak: json['currentStreak'] as int,
      bestStreak: json['bestStreak'] as int,
      streakUnit: json['streakUnit'] as String,
      todayStatus: json['todayStatus'] as String,
      nextMilestone: json['nextMilestone'] as int?,
      successRate30d: (json['successRate30d'] as num?)?.toDouble(),
      cleanSince: json['cleanSince'] == null ? null : DateTime.parse(json['cleanSince'] as String).toLocal(),
      totalCleanDays: json['totalCleanDays'] as int?,
      relapseCount: json['relapseCount'] as int?,
      savedMoney: saved?['money'] == null ? null : Money.fromJson(saved!['money'] as Map<String, dynamic>),
      savedMinutes: saved?['minutes'] as int?,
    );
  }

  /// Optimistic update after a check-in, replaced by the server's numbers a moment later.
  HabitStats optimisticCheckIn(String status) => HabitStats(
        currentStreak: status == 'done' && !isDoneToday ? currentStreak + 1 : currentStreak,
        bestStreak: status == 'done' && currentStreak + 1 > bestStreak ? currentStreak + 1 : bestStreak,
        streakUnit: streakUnit,
        todayStatus: status,
        nextMilestone: nextMilestone,
        successRate30d: successRate30d,
      );
}

class Habit {
  const Habit({
    required this.id,
    required this.kind,
    required this.name,
    required this.icon,
    required this.color,
    required this.schedule,
    required this.startedAt,
    required this.startDate,
    required this.costPerDay,
    required this.minutesPerDay,
    required this.why,
    required this.reminderTimes,
    required this.archived,
    required this.stats,
  });

  final String id;
  final HabitKind kind;
  final String name;
  final String icon;

  /// "#RRGGBB"
  final String color;
  final Schedule schedule;
  final DateTime startedAt;

  /// "YYYY-MM-DD" in the user's timezone
  final String startDate;
  final Money? costPerDay;
  final int? minutesPerDay;
  final String? why;

  /// "HH:mm"
  final List<String> reminderTimes;
  final bool archived;
  final HabitStats stats;

  bool get isQuit => kind == HabitKind.quit;

  Habit copyWith({HabitStats? stats}) => Habit(
        id: id,
        kind: kind,
        name: name,
        icon: icon,
        color: color,
        schedule: schedule,
        startedAt: startedAt,
        startDate: startDate,
        costPerDay: costPerDay,
        minutesPerDay: minutesPerDay,
        why: why,
        reminderTimes: reminderTimes,
        archived: archived,
        stats: stats ?? this.stats,
      );

  factory Habit.fromJson(Map<String, dynamic> json) => Habit(
        id: json['id'] as String,
        kind: json['kind'] == 'quit' ? HabitKind.quit : HabitKind.build,
        name: json['name'] as String,
        icon: json['icon'] as String,
        color: json['color'] as String,
        schedule: Schedule.fromJson(json['schedule'] as Map<String, dynamic>),
        startedAt: DateTime.parse(json['startedAt'] as String).toLocal(),
        startDate: json['startDate'] as String,
        costPerDay: json['costPerDay'] == null ? null : Money.fromJson(json['costPerDay'] as Map<String, dynamic>),
        minutesPerDay: json['minutesPerDay'] as int?,
        why: json['why'] as String?,
        reminderTimes: (json['reminderTimes'] as List<dynamic>).cast<String>(),
        archived: json['archived'] as bool,
        stats: HabitStats.fromJson(json['stats'] as Map<String, dynamic>),
      );
}

/// What the editor produces; serialized for POST / PATCH.
class HabitDraft {
  HabitDraft({
    required this.kind,
    this.name = '',
    this.icon = 'spark',
    this.color = '#46BEBC',
    this.schedule = const Schedule.daily(),
    DateTime? startedAt,
    this.costPerDay,
    this.minutesPerDay,
    this.why,
    List<String>? reminderTimes,
  })  : startedAt = startedAt ?? DateTime.now(),
        reminderTimes = reminderTimes ?? [];

  factory HabitDraft.from(Habit h) => HabitDraft(
        kind: h.kind,
        name: h.name,
        icon: h.icon,
        color: h.color,
        schedule: h.schedule,
        startedAt: h.startedAt,
        costPerDay: h.costPerDay,
        minutesPerDay: h.minutesPerDay,
        why: h.why,
        reminderTimes: [...h.reminderTimes],
      );

  HabitKind kind;
  String name;
  String icon;
  String color;
  Schedule schedule;
  DateTime startedAt;
  Money? costPerDay;
  int? minutesPerDay;
  String? why;
  List<String> reminderTimes;

  Map<String, dynamic> toJson({bool includeKind = true}) => {
        if (includeKind) 'kind': kind.name,
        'name': name.trim(),
        'icon': icon,
        'color': color,
        'schedule': schedule.toJson(),
        'startedAt': startedAt.toUtc().toIso8601String(),
        'costPerDay': costPerDay?.toInputJson(),
        'minutesPerDay': minutesPerDay,
        'why': (why?.trim().isEmpty ?? true) ? null : why!.trim(),
        'reminderTimes': reminderTimes,
      };
}
