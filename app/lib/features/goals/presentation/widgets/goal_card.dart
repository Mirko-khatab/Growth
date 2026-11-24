import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/goal.dart';

/// "6 / 24 books", "85 / 80 kg", or the percentage for checklist goals.
String goalValueLabel(Goal g, Fmt fmt) {
  if (!g.isNumeric || g.progress.current == null || g.targetValue == null) return fmt.percent(g.progress.ratio);
  final unit = g.unit == null ? '' : ' ${g.unit}';
  return '${fmt.decimal(g.progress.current!)} / ${fmt.decimal(g.targetValue!)}$unit';
}

/// Goal summary with a progress ring. [compact] is the Today-carousel variant.
class GoalCard extends ConsumerWidget {
  const GoalCard({super.key, required this.goal, this.compact = false});

  final Goal goal;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final color = HabitColors.parse(goal.color);
    final days = goal.daysLeft;

    final ring = ProgressRing(
      progress: goal.progress.ratio,
      size: compact ? 52 : 60,
      stroke: 5,
      color: goal.progress.reached ? c.success : color,
      child: Icon(GoalIcons.of(goal.icon), color: color, size: compact ? 20 : 24),
    );

    final deadline = days == null || goal.progress.reached
        ? null
        : Text(
            days < 0 ? l10n.goalPastDeadline : fmt.n(l10n.goalDaysLeft(days)),
            style:
                context.text.labelSmall?.copyWith(color: days < 0 ? c.danger : (days <= 7 ? c.warning : c.onBgMuted)),
          );

    return GlassCard(
      onTap: () => context.push(Routes.goalDetail(goal.id)),
      padding: EdgeInsets.all(compact ? Space.md : Space.lg),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ring,
                const Spacer(),
                Text(goal.title, style: context.text.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(goalValueLabel(goal, fmt), style: context.text.labelSmall, maxLines: 1),
              ],
            )
          : Row(
              children: [
                ring,
                Space.gapLg,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(goal.title, style: context.text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      Text(goalValueLabel(goal, fmt), style: context.text.bodySmall),
                      if (deadline != null) deadline,
                    ],
                  ),
                ),
                Text(fmt.percent(goal.progress.ratio), style: context.text.titleLarge?.copyWith(color: color)),
              ],
            ),
    );
  }
}
