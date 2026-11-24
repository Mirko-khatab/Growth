import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/utils/formatters.dart';
import 'review_models.dart';

/// Server insights are codes + params; this words them in the user's language.
/// Unknown codes (from a newer server) return null and are simply not shown.
String? insightText(Insight i, Fmt fmt) {
  final l = fmt.l10n;
  String s(String k) => '${i.params[k]}';
  int n(String k) => (i.params[k] as num).round();
  final text = switch (i.code) {
    'habit_best' => l.insHabitBest(s('name'), n('pct')),
    'habit_struggling' => l.insHabitStruggling(s('name'), n('pct')),
    'tasks_up' => l.insTasksUp(n('pct'), n('points')),
    'tasks_down' => l.insTasksDown(n('pct'), n('points')),
    'perfect_days' => l.insPerfectDays(n('count')),
    'spending_up' => l.insSpendingUp(n('pct')),
    'spending_down' => l.insSpendingDown(n('pct')),
    'top_category' => l.insTopCategory(s('label')),
    'gym_more' => l.insGymMore(n('count'), n('previous')),
    'gym_missed' => l.insGymMissed(n('previous')),
    'weight_change' => l.insWeightChange(fmt.signed(i.params['kg'] as num)),
    'mood_up' => l.insMoodUp(fmt.decimal((i.params['mood'] as num).toDouble())),
    'mood_down' => l.insMoodDown(fmt.decimal((i.params['mood'] as num).toDouble())),
    _ => null,
  };
  return text == null ? null : fmt.n(text);
}

/// Icon + color per tone; the sentence itself always carries the meaning (never color alone).
(IconData, Color) insightStyle(InsightTone tone, GrowthColors c) => switch (tone) {
      InsightTone.good => (Icons.trending_up_rounded, c.success),
      InsightTone.warn => (Icons.priority_high_rounded, c.warning),
      InsightTone.info => (Icons.lightbulb_outline_rounded, c.primary),
    };
