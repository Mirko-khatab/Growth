import '../../../l10n/generated/app_localizations.dart';
import '../domain/task.dart';

/// Localized names for task enums, shared by tasks and goals.
extension TaskLabels on AppLocalizations {
  String category(TaskCategory c) => switch (c) {
        TaskCategory.personal => catPersonal,
        TaskCategory.work => catWork,
        TaskCategory.health => catHealth,
        TaskCategory.learning => catLearning,
        TaskCategory.home => catHome,
        TaskCategory.family => catFamily,
        TaskCategory.finance => catFinance,
        TaskCategory.other => catOther,
      };

  String priority(TaskPriority p) => switch (p) {
        TaskPriority.high => priorityHigh,
        TaskPriority.medium => priorityMedium,
        TaskPriority.low => priorityLow,
      };

  String repeat(RecurrenceType r) => switch (r) {
        RecurrenceType.none => repeatNone,
        RecurrenceType.daily => repeatDaily,
        RecurrenceType.weekdays => repeatWeekdays,
        RecurrenceType.monthly => repeatMonthly,
      };
}
