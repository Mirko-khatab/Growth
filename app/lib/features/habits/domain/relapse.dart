class RelapseReason {
  const RelapseReason(
      {required this.id, required this.key, required this.label, required this.icon, required this.custom});

  final String id;

  /// stable preset key ("boredom"), null for custom reasons
  final String? key;
  final String label;
  final String icon;
  final bool custom;

  factory RelapseReason.fromJson(Map<String, dynamic> json) => RelapseReason(
        id: json['id'] as String,
        key: json['key'] as String?,
        label: json['label'] as String,
        icon: json['icon'] as String,
        custom: json['custom'] as bool,
      );
}

class Relapse {
  const Relapse({
    required this.id,
    required this.occurredAt,
    required this.reason,
    required this.trigger,
    required this.mood,
    required this.note,
  });

  final String id;
  final DateTime occurredAt;
  final RelapseReason? reason;
  final String? trigger;

  /// 1..5
  final int? mood;
  final String? note;

  factory Relapse.fromJson(Map<String, dynamic> json) => Relapse(
        id: json['id'] as String,
        occurredAt: DateTime.parse(json['occurredAt'] as String).toLocal(),
        reason: json['reason'] == null ? null : RelapseReason.fromJson(json['reason'] as Map<String, dynamic>),
        trigger: json['trigger'] as String?,
        mood: json['mood'] as int?,
        note: json['note'] as String?,
      );
}

class RelapseDraft {
  RelapseDraft({DateTime? occurredAt}) : occurredAt = occurredAt ?? DateTime.now();

  DateTime occurredAt;
  String? reasonId;
  String? trigger;
  int? mood;
  String? note;

  Map<String, dynamic> toJson() => {
        'occurredAt': occurredAt.toUtc().toIso8601String(),
        'reasonId': reasonId,
        'trigger': (trigger?.trim().isEmpty ?? true) ? null : trigger!.trim(),
        'mood': mood,
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
      };
}

/// One cell of the history calendar, as labelled by the server.
class CalendarDay {
  const CalendarDay({required this.date, required this.status, this.count});

  /// "YYYY-MM-DD"
  final String date;

  /// before_start | future | done | skipped | missed | pending | not_scheduled | open | clean | relapse
  final String status;
  final int? count;

  factory CalendarDay.fromJson(Map<String, dynamic> json) => CalendarDay(
        date: json['date'] as String,
        status: json['status'] as String,
        count: json['count'] as int?,
      );
}

class ReasonCount {
  const ReasonCount(
      {required this.reasonId, required this.label, required this.icon, required this.count, required this.share});

  final String? reasonId;
  final String? label;
  final String? icon;
  final int count;
  final double share;

  factory ReasonCount.fromJson(Map<String, dynamic> json) => ReasonCount(
        reasonId: json['reasonId'] as String?,
        label: json['label'] as String?,
        icon: json['icon'] as String?,
        count: json['count'] as int,
        share: (json['share'] as num).toDouble(),
      );
}

class RelapseReport {
  const RelapseReport({
    required this.total,
    required this.topReasons,
    required this.advancedLocked,
    this.heatmap,
    this.peakWeekday,
    this.peakHour,
    this.topTriggers = const [],
    this.averageMood,
  });

  final int total;
  final List<ReasonCount> topReasons;
  final bool advancedLocked;

  /// [weekday 0=Mon..6][hour 0..23]
  final List<List<int>>? heatmap;
  final int? peakWeekday;
  final int? peakHour;
  final List<(String, int)> topTriggers;
  final double? averageMood;

  factory RelapseReport.fromJson(Map<String, dynamic> json) {
    final adv = json['advanced'] as Map<String, dynamic>?;
    final peak = adv?['peak'] as Map<String, dynamic>?;
    return RelapseReport(
      total: json['total'] as int,
      topReasons:
          (json['topReasons'] as List<dynamic>).map((e) => ReasonCount.fromJson(e as Map<String, dynamic>)).toList(),
      advancedLocked: json['advancedLocked'] as bool? ?? adv == null,
      heatmap: (adv?['heatmap'] as List<dynamic>?)?.map((row) => (row as List<dynamic>).cast<int>()).toList(),
      peakWeekday: peak?['weekday'] as int?,
      peakHour: peak?['hour'] as int?,
      topTriggers: ((adv?['topTriggers'] as List<dynamic>?) ?? const [])
          .map((e) => ((e as Map<String, dynamic>)['text'] as String, e['count'] as int))
          .toList(),
      averageMood: (adv?['averageMood'] as num?)?.toDouble(),
    );
  }
}
