import '../../tasks/domain/task.dart';

enum GoalType { increment, absolute, milestones }

enum GoalStatus { active, completed, archived }

class GoalProgress {
  const GoalProgress({required this.current, required this.ratio, required this.reached});

  final double? current;

  /// 0..1
  final double ratio;
  final bool reached;

  factory GoalProgress.fromJson(Map<String, dynamic> json) => GoalProgress(
        current: (json['current'] as num?)?.toDouble(),
        ratio: (json['ratio'] as num).toDouble(),
        reached: json['reached'] as bool,
      );
}

class Goal {
  const Goal({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.type,
    required this.startValue,
    required this.targetValue,
    required this.unit,
    required this.deadline,
    required this.daysLeft,
    required this.icon,
    required this.color,
    required this.status,
    required this.progress,
  });

  final String id;
  final String title;
  final String? description;
  final TaskCategory category;
  final GoalType type;
  final double? startValue;
  final double? targetValue;
  final String? unit;
  final String? deadline;
  final int? daysLeft;
  final String icon;
  final String color;
  final GoalStatus status;
  final GoalProgress progress;

  bool get isNumeric => type != GoalType.milestones;

  factory Goal.fromJson(Map<String, dynamic> json) => Goal(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String?,
        category: TaskCategory.values.asNameMap()[json['category']] ?? TaskCategory.other,
        type: GoalType.values.byName(json['type'] as String),
        startValue: (json['startValue'] as num?)?.toDouble(),
        targetValue: (json['targetValue'] as num?)?.toDouble(),
        unit: json['unit'] as String?,
        deadline: json['deadline'] as String?,
        daysLeft: json['daysLeft'] as int?,
        icon: json['icon'] as String,
        color: json['color'] as String,
        status: GoalStatus.values.byName(json['status'] as String),
        progress: GoalProgress.fromJson(json['progress'] as Map<String, dynamic>),
      );
}

class GoalEntry {
  const GoalEntry({required this.id, required this.date, required this.value, required this.note});

  final String id;
  final String date;
  final double value;
  final String? note;

  factory GoalEntry.fromJson(Map<String, dynamic> json) => GoalEntry(
        id: json['id'] as String,
        date: json['date'] as String,
        value: (json['value'] as num).toDouble(),
        note: json['note'] as String?,
      );
}

class LinkedTask {
  const LinkedTask(
      {required this.id, required this.title, required this.dueDate, required this.recurring, required this.done});

  final String id;
  final String title;
  final String? dueDate;
  final bool recurring;
  final bool done;

  factory LinkedTask.fromJson(Map<String, dynamic> json) => LinkedTask(
        id: json['id'] as String,
        title: json['title'] as String,
        dueDate: json['dueDate'] as String?,
        recurring: json['recurring'] as bool,
        done: json['done'] as bool,
      );
}

class GoalDetail {
  const GoalDetail({required this.goal, required this.entries, required this.tasks});

  final Goal goal;
  final List<GoalEntry> entries;
  final List<LinkedTask> tasks;

  factory GoalDetail.fromJson(Map<String, dynamic> json) => GoalDetail(
        goal: Goal.fromJson(json),
        entries: (json['entries'] as List<dynamic>).map((e) => GoalEntry.fromJson(e as Map<String, dynamic>)).toList(),
        tasks: (json['tasks'] as List<dynamic>).map((e) => LinkedTask.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

class GoalDraft {
  GoalDraft({
    this.title = '',
    this.description,
    this.category = TaskCategory.personal,
    this.type = GoalType.increment,
    this.startValue,
    this.targetValue,
    this.unit,
    this.deadline,
    this.icon = 'flag',
    this.color = '#46BEBC',
  });

  factory GoalDraft.from(Goal g) => GoalDraft(
        title: g.title,
        description: g.description,
        category: g.category,
        type: g.type,
        startValue: g.startValue,
        targetValue: g.targetValue,
        unit: g.unit,
        deadline: g.deadline,
        icon: g.icon,
        color: g.color,
      );

  String title;
  String? description;
  TaskCategory category;
  GoalType type;
  double? startValue;
  double? targetValue;
  String? unit;
  String? deadline;
  String icon;
  String color;

  Map<String, dynamic> toJson({bool includeType = true}) => {
        'title': title.trim(),
        'description': (description?.trim().isEmpty ?? true) ? null : description!.trim(),
        'category': category.name,
        if (includeType) 'type': type.name,
        'startValue': type == GoalType.milestones ? null : startValue,
        'targetValue': type == GoalType.milestones ? null : targetValue,
        'unit': (unit?.trim().isEmpty ?? true) ? null : unit!.trim(),
        'deadline': deadline,
        'icon': icon,
        'color': color,
      };
}
