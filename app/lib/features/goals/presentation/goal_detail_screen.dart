import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/design_system/icon_sets.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../domain/goal.dart';
import 'goals_providers.dart';
import 'widgets/goal_card.dart';

class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({super.key, required this.goalId});

  final String goalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final detail = ref.watch(goalDetailProvider(goalId));

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: l10n.goalEdit,
            onPressed: () => context.push(Routes.goalEdit(goalId)),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: AmbientBackground(
        child: detail.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: ''),
          data: (d) => ListView(
            padding: EdgeInsets.fromLTRB(
              Space.page,
              MediaQuery.paddingOf(context).top + kToolbarHeight,
              Space.page,
              Space.xxxl + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              _Hero(goal: d.goal),
              if (d.goal.isNumeric && d.entries.length >= 2) ...[Space.gapLg, _ProgressChart(detail: d)],
              Space.gapXl,
              if (d.goal.isNumeric) ...[
                SectionHeader(title: l10n.goalHistory),
                _Entries(detail: d),
              ] else ...[
                SectionHeader(title: l10n.goalLinkedTasks),
                _LinkedTasks(tasks: d.tasks),
              ],
            ].animate(interval: 40.ms).fadeIn(duration: 300.ms).slideY(begin: 0.04, end: 0),
          ),
        ),
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final color = HabitColors.parse(goal.color);

    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        children: [
          Text(goal.title, style: context.text.headlineSmall, textAlign: TextAlign.center),
          if (goal.description != null) ...[
            Space.gapXs,
            Text(goal.description!, style: context.text.bodySmall, textAlign: TextAlign.center),
          ],
          Space.gapXl,
          ProgressRing(
            progress: goal.progress.ratio,
            size: 150,
            stroke: 12,
            color: goal.progress.reached ? c.success : color,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(fmt.percent(goal.progress.ratio), style: context.text.displaySmall),
                Icon(GoalIcons.of(goal.icon), color: color),
              ],
            ),
          ),
          Space.gapLg,
          Text(goalValueLabel(goal, fmt), style: context.text.titleMedium),
          if (goal.daysLeft != null && !goal.progress.reached)
            Text(
              goal.daysLeft! < 0 ? l10n.goalPastDeadline : fmt.n(l10n.goalDaysLeft(goal.daysLeft!)),
              style: context.text.bodySmall,
            ),
          if (goal.isNumeric && goal.status == GoalStatus.active) ...[
            Space.gapXl,
            GradientButton(
              label: goal.type == GoalType.increment ? l10n.goalAddProgress : l10n.goalLogValue,
              icon: Icons.add_rounded,
              expand: false,
              onPressed: () => _addProgress(context, ref, goal),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addProgress(BuildContext context, WidgetRef ref, Goal goal) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: goal.type == GoalType.increment ? '1' : '');
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(goal.type == GoalType.increment ? l10n.goalAddProgress : l10n.goalLogValue),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: goal.type == GoalType.increment ? l10n.goalAmount : l10n.goalValue,
            suffixText: goal.unit,
          ),
          onSubmitted: (v) => Navigator.pop(ctx, double.tryParse(v.trim())),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.commonCancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text.trim())),
              child: Text(l10n.commonSave)),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    try {
      final reached = await ref.read(goalActionsProvider).addEntry(goal.id, value);
      if (reached && context.mounted) await showGoalCelebration(context, HabitColors.parse(goal.color));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }
}

/// The measured value (absolute goals) or running total (increment goals) over time,
/// with the target as a dashed line.
class _ProgressChart extends ConsumerWidget {
  const _ProgressChart({required this.detail});

  final GoalDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    final goal = detail.goal;
    final unit = goal.unit == null ? '' : ' ${goal.unit}';
    var running = goal.startValue ?? 0.0;
    return GlassCard(
      child: TrendLineChart(
        color: HabitColors.parse(goal.color),
        target: goal.targetValue,
        formatValue: (v) => '${fmt.decimal(v)}$unit',
        points: [
          for (final e in detail.entries.reversed)
            TrendPoint(
              label: fmt.n(context.l10n.dayMonth(Dates.parseYmd(e.date))),
              value: goal.type == GoalType.increment ? (running += e.value) : e.value,
            ),
        ],
      ),
    );
  }
}

class _Entries extends ConsumerWidget {
  const _Entries({required this.detail});

  final GoalDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    final l10n = context.l10n;
    final goal = detail.goal;
    if (detail.entries.isEmpty) return const SizedBox.shrink();

    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        children: [
          for (final e in detail.entries.take(30))
            ListTile(
              title: Text(
                goal.type == GoalType.increment
                    ? fmt.signed(e.value, goal.unit == null ? '' : ' ${goal.unit}')
                    : '${fmt.decimal(e.value)}${goal.unit == null ? '' : ' ${goal.unit}'}',
                style: context.text.titleMedium,
              ),
              subtitle: Text(fmt.n(l10n.dayMonth(Dates.parseYmd(e.date)))),
              trailing: IconButton(
                tooltip: l10n.commonDelete,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => ref.read(goalActionsProvider).removeEntry(goal.id, e.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _LinkedTasks extends StatelessWidget {
  const _LinkedTasks({required this.tasks});

  final List<LinkedTask> tasks;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (tasks.isEmpty) {
      return GlassCard(child: Text(context.l10n.goalLinkedTasksEmpty, style: context.text.bodyMedium));
    }
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        children: [
          for (final t in tasks)
            ListTile(
              leading: Icon(
                t.recurring
                    ? Icons.repeat_rounded
                    : (t.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked),
                color: t.done ? c.success : c.onBgMuted,
              ),
              title: Text(
                t.title,
                style: TextStyle(
                    decoration: t.done ? TextDecoration.lineThrough : null, color: t.done ? c.onBgMuted : null),
              ),
            ),
        ],
      ),
    );
  }
}
