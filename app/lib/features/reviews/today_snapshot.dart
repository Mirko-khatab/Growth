import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/formatters.dart';
import '../gym/presentation/gym_screen.dart';
import 'reviews_data.dart';

/// Three glanceable tiles on Today: calories & water, money this month, training.
/// One request (/dashboard); each tile jumps to its module.
class TodaySnapshot extends ConsumerWidget {
  const TodaySnapshot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final d = ref.watch(dashboardProvider).valueOrNull;
    if (d == null) return const SizedBox(height: 112);

    void openGym(GymTab tab) {
      ref.read(gymTabProvider.notifier).state = tab;
      context.go(Routes.gym);
    }

    final over = d.remainingKcal < 0;
    return SizedBox(
      height: 112,
      child: Row(
        children: [
          _Tile(
            onTap: () => openGym(GymTab.nutrition),
            leading: ProgressRing(
              progress: d.targetWaterMl == 0 ? 0 : d.waterMl / d.targetWaterMl,
              size: 34,
              stroke: 4,
              child: Icon(Icons.water_drop_rounded, size: 14, color: c.primary),
            ),
            value: fmt.n('${d.remainingKcal.abs()}'),
            label: over ? l10n.nutOver : l10n.dashCaloriesLeft,
            valueColor: over ? c.danger : null,
          ),
          Space.gapSm,
          _Tile(
            onTap: () => context.go(Routes.finance),
            leading: Icon(Icons.north_east_rounded, color: c.chartExpense),
            value: fmt.money(d.spent),
            label: l10n.dashSpent,
          ),
          Space.gapSm,
          _Tile(
            onTap: () => openGym(GymTab.training),
            leading: Icon(
              d.trainedToday ? Icons.check_circle_rounded : Icons.fitness_center_rounded,
              color: d.trainedToday ? c.success : c.primary,
            ),
            value: d.trainedToday ? l10n.dashTrained : (d.nextWorkout ?? '—'),
            label: d.trainedToday || d.nextWorkout != null ? l10n.dashWorkout : l10n.dashNoPlan,
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.onTap, required this.leading, required this.value, required this.label, this.valueColor});

  final VoidCallback onTap;
  final Widget leading;
  final String value;
  final String label;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading,
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value, style: context.text.titleMedium?.copyWith(color: valueColor), maxLines: 1),
            ),
            Text(label, style: context.text.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}
