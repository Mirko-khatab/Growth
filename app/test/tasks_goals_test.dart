import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/l10n/locale_controller.dart';
import 'package:growth/core/utils/dates.dart';
import 'package:growth/core/utils/formatters.dart';
import 'package:growth/features/goals/domain/goal.dart';
import 'package:growth/features/goals/presentation/widgets/goal_card.dart';
import 'package:growth/features/tasks/domain/task.dart';
import 'package:growth/l10n/generated/app_localizations.dart';

Goal goal({required GoalType type, double? current, double? target, double ratio = 0.5, String? unit}) => Goal(
      id: 'g',
      title: 'Goal',
      description: null,
      category: TaskCategory.personal,
      type: type,
      startValue: 0,
      targetValue: target,
      unit: unit,
      deadline: null,
      daysLeft: null,
      icon: 'flag',
      color: '#45C1BE',
      status: GoalStatus.active,
      progress: GoalProgress(current: current, ratio: ratio, reached: false),
    );

void main() {
  final fmt = Fmt(lookupAppLocalizations(const Locale('en')), 'en', DigitStyle.western);

  group('Dates', () {
    test('week start follows the locale', () {
      final thursday = DateTime(2026, 11, 26);
      expect(Dates.weekStart(thursday, DateTime.monday), DateTime(2026, 11, 23));
      expect(Dates.weekStart(thursday, DateTime.saturday), DateTime(2026, 11, 21));
      expect(Dates.weekStart(DateTime(2026, 11, 21), DateTime.saturday), DateTime(2026, 11, 21));
    });

    test('addDays is calendar-based', () {
      expect(Dates.addDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
      expect(Dates.addDays(DateTime(2026, 3, 1), -1), DateTime(2026, 2, 28));
    });
  });

  test('Fmt.decimal trims trailing zeros', () {
    expect(fmt.decimal(6), '6');
    expect(fmt.decimal(72.5), '72.5');
    expect(fmt.decimal(100), '100');
    expect(fmt.decimal(0.25), '0.25');
    expect(Fmt(fmt.l10n, 'ckb', DigitStyle.eastern).decimal(72.5), '٧٢.٥');
  });

  test('goal value labels', () {
    expect(goalValueLabel(goal(type: GoalType.increment, current: 6, target: 24, unit: 'books'), fmt), '6 / 24 books');
    expect(goalValueLabel(goal(type: GoalType.absolute, current: 85.5, target: 80, unit: 'kg'), fmt), '85.5 / 80 kg');
    expect(goalValueLabel(goal(type: GoalType.milestones, ratio: 0.25), fmt), '25%');
  });

  group('Task JSON', () {
    test('parses a recurring task and tolerates unknown categories', () {
      final t = TaskItem.fromJson({
        'id': 't1',
        'title': 'Gym',
        'notes': null,
        'category': 'something-new',
        'priority': 'high',
        'dueDate': '2026-11-01',
        'dueTime': '18:30',
        'recurrence': {
          'type': 'weekdays',
          'days': [1, 3, 5]
        },
        'endDate': null,
        'goalId': null,
        'done': true,
        'overdue': false,
      });
      expect(t.category, TaskCategory.other);
      expect(t.recurrence.days, [1, 3, 5]);
      expect(t.done, isTrue);
    });

    test('drafts only send an end date for recurring tasks', () {
      final draft = TaskDraft(title: '  Pay rent ', dueDate: '2026-11-30', endDate: '2026-12-31');
      expect(draft.toJson()['title'], 'Pay rent');
      expect(draft.toJson()['endDate'], isNull);
      draft.recurrence = const Recurrence(RecurrenceType.monthly);
      expect(draft.toJson()['endDate'], '2026-12-31');
    });
  });
}
