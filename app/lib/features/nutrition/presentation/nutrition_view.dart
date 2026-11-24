import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/entitlements/entitlement_gate.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../domain/nutrition_models.dart';
import 'nutrition_labels.dart';
import 'nutrition_providers.dart';
import 'widgets/food_picker.dart';
import 'widgets/targets_sheet.dart';

/// The Nutrition half of the Gym tab, as slivers so it shares the tab's scroll view.
List<Widget> nutritionSlivers(BuildContext context, WidgetRef ref) {
  final selected = ref.watch(nutritionDateProvider);
  final date = Dates.ymd(selected);
  final day = ref.watch(nutritionDayProvider(date));
  final l10n = context.l10n;

  return [
    SliverToBoxAdapter(child: _DateSwitcher(date: selected)),
    const SliverToBoxAdapter(child: Space.gapMd),
    ...day.when<List<Widget>>(
      loading: () =>
          [const SliverToBoxAdapter(child: SizedBox(height: 240, child: Center(child: CircularProgressIndicator())))],
      error: (e, _) => [
        SliverToBoxAdapter(child: EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: ''))
      ],
      data: (d) => [
        SliverToBoxAdapter(child: _CalorieCard(day: d)),
        const SliverToBoxAdapter(child: Space.gapMd),
        SliverToBoxAdapter(child: _ActivityRow(day: d)),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: _PlanButton(date: date)),
        for (final meal in Meal.values)
          SliverToBoxAdapter(child: _MealSection(date: date, meal: meal, entries: d.meals[meal]!)),
        const SliverToBoxAdapter(child: Space.gapMd),
        SliverToBoxAdapter(child: _WeightCard(weightKg: d.weightKg)),
      ],
    ),
  ];
}

class _DateSwitcher extends ConsumerWidget {
  const _DateSwitcher({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final today = Dates.dateOnly(DateTime.now());
    void shift(int days) => ref.read(nutritionDateProvider.notifier).state = Dates.addDays(date, days);
    return Row(
      children: [
        IconButton(
            onPressed: () => shift(-1),
            icon: Icon(context.isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded)),
        Expanded(
          child: Text(
            date == today ? l10n.navToday : fmt.n('${l10n.weekdayName(date.weekday)} · ${l10n.dayMonth(date)}'),
            textAlign: TextAlign.center,
            style: context.text.titleMedium,
          ),
        ),
        IconButton(
          onPressed: date.isBefore(today) ? () => shift(1) : null,
          icon: Icon(context.isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
        ),
        IconButton(
            tooltip: l10n.nutTargets, onPressed: () => showTargetsSheet(context), icon: const Icon(Icons.tune_rounded)),
      ],
    );
  }
}

class _CalorieCard extends ConsumerWidget {
  const _CalorieCard({required this.day});

  final NutritionDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final over = day.remainingKcal < 0;
    final budget = day.targets.kcal + day.activity.activeKcal;

    Widget figure(String label, num value) => Column(
          children: [
            Text(fmt.n(value.round()), style: context.text.titleMedium),
            Text(label, style: context.text.labelSmall),
          ],
        );

    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              figure(l10n.nutEaten, day.kcal),
              ProgressRing(
                progress: budget == 0 ? 0 : day.kcal / budget,
                size: 140,
                stroke: 12,
                color: over ? c.danger : c.primary,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(fmt.n(day.remainingKcal.abs()), style: context.text.headlineMedium),
                    Text(over ? l10n.nutOver : l10n.nutRemaining, style: context.text.labelMedium),
                  ],
                ),
              ),
              figure(l10n.nutBurned, day.activity.activeKcal),
            ],
          ),
          Space.gapLg,
          if (day.macrosLocked)
            const ProTeaser()
          else
            Row(
              children: [
                _MacroBar(label: l10n.nutProtein, value: day.proteinG ?? 0, target: day.targets.proteinG),
                Space.gapMd,
                _MacroBar(label: l10n.nutCarbs, value: day.carbsG ?? 0, target: day.targets.carbsG),
                Space.gapMd,
                _MacroBar(label: l10n.nutFat, value: day.fatG ?? 0, target: day.targets.fatG),
              ],
            ),
        ],
      ),
    );
  }
}

class _MacroBar extends ConsumerWidget {
  const _MacroBar({required this.label, required this.value, required this.target});

  final String label;
  final double value;
  final int? target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    final text = target == null
        ? fmt.n(context.l10n.nutGrams(fmt.decimal(value)))
        : fmt.n(context.l10n.nutGrams('${value.round()} / $target'));
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.labelMedium),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: Radii.brPill,
            child: LinearProgressIndicator(
              value: target == null || target == 0 ? 0 : (value / target!).clamp(0, 1),
              minHeight: 6,
              backgroundColor: c.glassBorder,
              color: c.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(text, style: context.text.labelSmall),
        ],
      ),
    );
  }
}

class _ActivityRow extends ConsumerWidget {
  const _ActivityRow({required this.day});

  final NutritionDay day;

  Future<void> _editSteps(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final steps = TextEditingController(text: '${day.activity.steps}');
    final kcal = TextEditingController(text: '${day.activity.activeKcal}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.nutActivity),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: steps,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l10n.nutSteps)),
            Space.gapMd,
            TextField(
                controller: kcal,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l10n.nutActiveKcal)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonSave)),
        ],
      ),
    );
    final s = int.tryParse(steps.text.trim());
    final k = int.tryParse(kcal.text.trim());
    steps.dispose();
    kcal.dispose();
    if (ok != true) return;
    await ref.read(nutritionDayProvider(day.date).notifier).setActivity(steps: s, activeKcal: k);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final a = day.activity;

    Future<void> water(int ml) async {
      HapticFeedback.lightImpact();
      try {
        await ref.read(nutritionDayProvider(day.date).notifier).addWater(ml);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
        }
      }
    }

    return Row(
      children: [
        Expanded(
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.water_drop_rounded, color: c.primary, size: 20),
                  Space.gapSm,
                  Text(l10n.nutWater, style: context.text.titleSmall)
                ]),
                Space.gapSm,
                ProgressRing(
                  progress: day.targets.waterMl == 0 ? 0 : a.waterMl / day.targets.waterMl,
                  size: 56,
                  stroke: 6,
                  child: Text(fmt.n('${(a.waterMl / 1000).toStringAsFixed(1)}L'), style: context.text.labelMedium),
                ),
                Space.gapSm,
                // wraps instead of overflowing on narrow phones / large text
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final ml in [250, 500])
                      ActionChip(
                          label: Text(fmt.n('+$ml')), onPressed: () => water(ml), visualDensity: VisualDensity.compact),
                    if (a.waterMl > 0)
                      IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => water(-250),
                          icon: const Icon(Icons.undo_rounded, size: 18)),
                  ],
                ),
              ],
            ),
          ),
        ),
        Space.gapMd,
        Expanded(
          child: GlassCard(
            onTap: () => _editSteps(context, ref),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.directions_walk_rounded, color: c.primary, size: 20),
                  Space.gapSm,
                  Text(l10n.nutSteps, style: context.text.titleSmall)
                ]),
                Space.gapSm,
                ProgressRing(
                  progress: day.targets.steps == 0 ? 0 : a.steps / day.targets.steps,
                  size: 56,
                  stroke: 6,
                  color: a.steps >= day.targets.steps ? c.success : c.primary,
                  child: Icon(Icons.edit_rounded, size: 16, color: c.onBgMuted),
                ),
                Space.gapSm,
                Text(fmt.n(l10n.nutOfTarget('${a.steps}', '${day.targets.steps}')), style: context.text.labelLarge),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PlanButton extends ConsumerWidget {
  const _PlanButton({required this.date});

  final String date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final hasPlan = (ref.watch(mealPlanProvider).valueOrNull ?? const <PlanItem>[]).isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Row(
        children: [
          if (hasPlan)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  try {
                    await ref.read(nutritionDayProvider(date).notifier).applyPlan();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.nutPlanLogged)));
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
                    }
                  }
                },
                icon: const Icon(Icons.playlist_add_check_rounded),
                label: Text(l10n.nutLogPlan),
              ),
            ),
          if (hasPlan) Space.gapSm,
          TextButton.icon(
            onPressed: () => context.push(Routes.nutritionPlan),
            icon: const Icon(Icons.restaurant_menu_rounded),
            label: Text(l10n.nutMealPlan),
          ),
          const Spacer(),
          TextButton(onPressed: () => quickAddFlow(context, ref, date: date), child: Text(l10n.nutQuickAdd)),
        ],
      ),
    );
  }
}

class _MealSection extends ConsumerWidget {
  const _MealSection({required this.date, required this.meal, required this.entries});

  final String date;
  final Meal meal;
  final List<LogEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final total = entries.fold<double>(0, (s, e) => s + e.kcal);

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Column(
          children: [
            ListTile(
              leading: Icon(mealIcon(meal), color: c.primary),
              title: Text(l10n.meal(meal), style: context.text.titleSmall),
              subtitle: entries.isEmpty ? Text(l10n.nutEmptyMeal, style: context.text.bodySmall) : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (total > 0) Text(fmt.n(l10n.nutKcalValue('${total.round()}')), style: context.text.labelLarge),
                  IconButton(
                    tooltip: l10n.nutAddFood,
                    onPressed: () => logFoodFlow(context, ref, date: date, meal: meal),
                    icon: Icon(Icons.add_circle_rounded, color: c.primary),
                  ),
                ],
              ),
            ),
            for (final e in entries)
              Dismissible(
                key: ValueKey(e.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: AlignmentDirectional.centerEnd,
                  padding: const EdgeInsetsDirectional.only(end: Space.xl),
                  child: Icon(Icons.delete_outline_rounded, color: c.danger),
                ),
                // the controller removes the row synchronously, so Dismissible is satisfied
                onDismissed: (_) => ref.read(nutritionDayProvider(date).notifier).deleteEntry(e),
                child: ListTile(
                  dense: true,
                  title: Text(e.name),
                  subtitle: Text(fmt.n(
                      '× ${fmt.decimal(e.servings)}${e.proteinG != null ? ' · ${l10n.nutProtein} ${e.proteinG!.round()}g' : ''}')),
                  trailing: Text(fmt.n('${e.kcal.round()}'), style: context.text.labelLarge),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WeightCard extends ConsumerWidget {
  const _WeightCard({required this.weightKg});

  final double? weightKg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    return GlassCard(
      onTap: () => context.push(Routes.nutritionWeight),
      child: Row(
        children: [
          Icon(Icons.monitor_weight_rounded, color: c.primary),
          Space.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.nutWeight, style: context.text.titleSmall),
                Text(weightKg == null ? l10n.nutNoWeight : '${fmt.decimal(weightKg!)} ${l10n.gymKg}',
                    style: context.text.bodyMedium),
              ],
            ),
          ),
          Icon(context.isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: c.onBgMuted),
        ],
      ),
    );
  }
}
