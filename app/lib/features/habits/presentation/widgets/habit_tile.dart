import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/habit.dart';
import 'check_button.dart';
import 'habit_card.dart';

/// A square, colorful habit tile for Today's 2-column grid: icon, name, the streak in big type,
/// and one tap to check in (build habits). Quit habits show days clean and open their detail.
class HabitTile extends ConsumerWidget {
  const HabitTile({super.key, required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    final color = HabitColors.parse(habit.color);
    final stats = habit.stats;
    final done = !habit.isQuit && stats.isDoneToday;
    final bg = Color.alphaBlend(color.withValues(alpha: done ? 0.22 : 0.12), c.glass);

    return GlassCard(
      color: bg,
      padding: const EdgeInsets.all(Space.md),
      onTap: () => context.push(Routes.habitDetail(habit.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: Radii.brMd),
                child: Icon(HabitIcons.of(habit.icon), color: color),
              ),
              const Spacer(),
              if (!habit.isQuit && stats.todayStatus != 'not_scheduled')
                CheckButton(done: done, color: color, size: 40, onTap: () => toggleCheckIn(context, ref, habit))
              else
                FireStreak(days: stats.currentStreak, alive: habit.isQuit ? stats.todayStatus == 'clean' : true, size: 26),
            ],
          ),
          const Spacer(),
          Text(habit.name, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            fmt.n('${stats.currentStreak}'),
            style: context.text.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.w800, height: 1.1),
          ),
          Text(
            habit.isQuit
                ? context.l10n.tileDaysClean
                : (stats.streakUnit == 'weeks' ? context.l10n.tileWeeksInRow : context.l10n.tileDaysInRow),
            style: context.text.labelSmall?.copyWith(color: c.onBgMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
