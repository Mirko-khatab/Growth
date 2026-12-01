enum TaskPriority { high, medium, low }

enum RecurrenceType { none, daily, weekdays, monthly }

/// Mirrors server/src/modules/tasks/tasks.domain.ts TASK_CATEGORIES.
enum TaskCategory { personal, work, health, learning, home, family, finance, other }

class Recurrence {
  const Recurrence(this.type, [this.days = const []]);

  static const none = Recurrence(RecurrenceType.none);

  final RecurrenceType type;

  /// ISO weekdays, only for [RecurrenceType.weekdays]
  final List<int> days;

  bool get isRecurring => type != RecurrenceType.none;

  factory Recurrence.fromJson(Map<String, dynamic> json) {
    final type = RecurrenceType.values.byName(json['type'] as String);
    return Recurrence(type, type == RecurrenceType.weekdays ? (json['days'] as List<dynamic>).cast<int>() : const []);
  }

  Map<String, dynamic> toJson() => {'type': type.name, if (type == RecurrenceType.weekdays) 'days': days};
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.notes,
    required this.category,
    required this.priority,
    required this.dueDate,
    required this.dueTime,
    required this.recurrence,
    required this.endDate,
    required this.goalId,
    this.reminderMinutes,
    required this.done,
    required this.overdue,
  });

  final String id;
  final String title;
  final String? notes;
  final TaskCategory category;
  final TaskPriority priority;

  /// "YYYY-MM-DD"; null = inbox
  final String? dueDate;

  /// "HH:mm"
  final String? dueTime;
  final Recurrence recurrence;
  final String? endDate;
  final String? goalId;

  /// remind this many minutes before [dueTime] (0 = at the time); null = no reminder
  final int? reminderMinutes;
  final bool done;
  final bool overdue;

  TaskItem copyWith({bool? done}) => TaskItem(
        id: id,
        title: title,
        notes: notes,
        category: category,
        priority: priority,
        dueDate: dueDate,
        dueTime: dueTime,
        recurrence: recurrence,
        endDate: endDate,
        goalId: goalId,
        reminderMinutes: reminderMinutes,
        done: done ?? this.done,
        overdue: overdue,
      );

  factory TaskItem.fromJson(Map<String, dynamic> json) => TaskItem(
        id: json['id'] as String,
        title: json['title'] as String,
        notes: json['notes'] as String?,
        category: TaskCategory.values.asNameMap()[json['category']] ?? TaskCategory.other,
        priority: TaskPriority.values.byName(json['priority'] as String),
        dueDate: json['dueDate'] as String?,
        dueTime: json['dueTime'] as String?,
        recurrence: Recurrence.fromJson(json['recurrence'] as Map<String, dynamic>),
        endDate: json['endDate'] as String?,
        goalId: json['goalId'] as String?,
        reminderMinutes: json['reminderMinutes'] as int?,
        done: json['done'] as bool? ?? false,
        overdue: json['overdue'] as bool? ?? false,
      );
}

/// Editor state; serialized for POST / PATCH.
class TaskDraft {
  TaskDraft({
    this.title = '',
    this.notes,
    this.category = TaskCategory.personal,
    this.priority = TaskPriority.medium,
    this.dueDate,
    this.dueTime,
    this.recurrence = Recurrence.none,
    this.endDate,
    this.goalId,
    this.reminderMinutes,
  });

  factory TaskDraft.from(TaskItem t) => TaskDraft(
        title: t.title,
        notes: t.notes,
        category: t.category,
        priority: t.priority,
        dueDate: t.dueDate,
        dueTime: t.dueTime,
        recurrence: t.recurrence,
        endDate: t.endDate,
        goalId: t.goalId,
        reminderMinutes: t.reminderMinutes,
      );

  String title;
  String? notes;
  TaskCategory category;
  TaskPriority priority;
  String? dueDate;
  String? dueTime;
  Recurrence recurrence;
  String? endDate;
  String? goalId;
  int? reminderMinutes;

  Map<String, dynamic> toJson() => {
        'title': title.trim(),
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
        'category': category.name,
        'priority': priority.name,
        'dueDate': dueDate,
        'dueTime': dueTime,
        'recurrence': recurrence.toJson(),
        'endDate': recurrence.isRecurring ? endDate : null,
        'goalId': goalId,
        // a reminder needs a day and a time
        'reminderMinutes': dueDate != null && dueTime != null ? reminderMinutes : null,
      };
}

class DaySummary {
  const DaySummary({required this.date, required this.due, required this.done});

  final String date;
  final int due;
  final int done;

  double? get ratio => due == 0 ? null : done / due;

  factory DaySummary.fromJson(Map<String, dynamic> json) =>
      DaySummary(date: json['date'] as String, due: json['due'] as int, done: json['done'] as int);
}

/// Result of completing / un-completing: the linked goal may have changed too.
typedef CompletionResult = ({TaskItem task, bool goalCompleted, String? goalId});
