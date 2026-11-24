import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/habit.dart';
import '../habits_providers.dart';
import 'check_button.dart';
import 'clean_timer.dart';

/// One habit in a list. Build habits get a check-in button; quit habits a live clean counter.
class HabitCard extends ConsumerWidget {
  const HabitCard({super.key, required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    final color = HabitColors.parse(habit.color);
    final stats = habit.stats;
    final alive = habit.isQuit ? stats.todayStatus == 'clean' : stats.isHandledToday;

    return GlassCard(
      tinted: !habit.isQuit && stats.isDoneToday,
      onTap: () => context.push(Routes.habitDetail(habit.id)),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: Radii.brMd),
            child: Icon(HabitIcons.of(habit.icon), color: color),
          ),
          Space.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(habit.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                if (habit.isQuit && stats.cleanSince != null)
                  CleanTimer(since: stats.cleanSince!, style: context.text.bodySmall?.copyWith(color: c.onBgMuted))
                else
                  Text(fmt.streak(stats.currentStreak, stats.streakUnit), style: context.text.bodySmall),
              ],
            ),
          ),
          FireStreak(days: stats.currentStreak, alive: alive, size: 24),
          if (!habit.isQuit) ...[
            Space.gapMd,
            stats.todayStatus == 'not_scheduled'
                ? Icon(Icons.bedtime_outlined, color: c.onBgMuted)
                : CheckButton(
                    done: stats.isDoneToday,
                    color: color,
                    onTap: () => toggleCheckIn(context, ref, habit),
                  ),
          ],
        ],
      ),
    );
  }
}

/// Shared by the habit list, Today screen and detail screen.
Future<void> toggleCheckIn(BuildContext context, WidgetRef ref, Habit habit) async {
  final controller = ref.read(habitsControllerProvider.notifier);
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (habit.stats.isDoneToday) {
      await controller.undoCheckIn(habit);
      return;
    }
    final milestone = await controller.checkIn(habit);
    if (milestone != null && context.mounted) {
      final fmt = ref.fmt(context);
      final weeks = habit.stats.streakUnit == 'weeks';
      await showCelebration(
        context,
        title: fmt.n(weeks ? l10n.celebrateWeeks(milestone) : l10n.celebrateDays(milestone)),
        body: l10n.celebrateBody,
        color: HabitColors.parse(habit.color),
        hero: FireStreak(days: milestone < 30 ? 30 : milestone, size: 88, showCount: false),
      );
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
  }
}
