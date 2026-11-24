import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/formatters.dart';
import '../domain/nutrition_models.dart';
import 'nutrition_labels.dart';
import 'nutrition_providers.dart';
import 'widgets/food_picker.dart';

/// The coach's diet plan as a daily template: foods and servings per meal.
class MealPlanScreen extends ConsumerStatefulWidget {
  const MealPlanScreen({super.key});

  @override
  ConsumerState<MealPlanScreen> createState() => _MealPlanScreenState();
}

class _MealPlanScreenState extends ConsumerState<MealPlanScreen> {
  List<PlanItem>? _items;
  bool _saving = false;

  Future<void> _add(Meal meal) async {
    final food = await showFoodPicker(context);
    if (food != null) setState(() => _items!.add(PlanItem(meal: meal, food: food, servings: 1)));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(nutritionActionsProvider).setPlan(_items!);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final plan = ref.watch(mealPlanProvider);
    // copy once so edits stay local until saved
    _items ??= plan.valueOrNull?.map((i) => PlanItem(meal: i.meal, food: i.food, servings: i.servings)).toList();
    final items = _items;
    final total = items?.fold<double>(0, (s, i) => s + i.kcal) ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.nutMealPlan),
        actions: [
          if (total > 0)
            Center(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: Space.lg),
                child: Text(fmt.n(l10n.nutKcalValue('${total.round()}')), style: context.text.labelLarge),
              ),
            ),
        ],
      ),
      body: AmbientBackground(
        animate: false,
        child: items == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(
                    Space.page, Space.md, Space.page, Space.xxxl + MediaQuery.paddingOf(context).bottom),
                children: [
                  if (items.isEmpty) ...[Text(l10n.nutMealPlanEmpty, style: context.text.bodyMedium), Space.gapLg],
                  for (final meal in Meal.values) ...[
                    GlassCard(
                      padding: const EdgeInsets.symmetric(vertical: Space.sm),
                      child: Column(
                        children: [
                          ListTile(
                            leading: Icon(mealIcon(meal), color: c.primary),
                            title: Text(l10n.meal(meal), style: context.text.titleSmall),
                            trailing: IconButton(
                                onPressed: () => _add(meal), icon: Icon(Icons.add_circle_rounded, color: c.primary)),
                          ),
                          for (final item in items.where((i) => i.meal == meal))
                            ListTile(
                              key: ObjectKey(item),
                              dense: true,
                              title: Text(item.food.name),
                              subtitle:
                                  Text('${item.food.serving} · ${fmt.n(l10n.nutKcalValue('${item.kcal.round()}'))}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: item.servings > 0.5 ? () => setState(() => item.servings -= 0.5) : null,
                                    icon: const Icon(Icons.remove_rounded, size: 18),
                                  ),
                                  Text(fmt.n('× ${fmt.decimal(item.servings)}'), style: context.text.labelLarge),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(() => item.servings += 0.5),
                                    icon: const Icon(Icons.add_rounded, size: 18),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(() => items.remove(item)),
                                    icon: Icon(Icons.close_rounded, size: 18, color: c.onBgMuted),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    Space.gapMd,
                  ],
                  Space.gapLg,
                  GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
                ],
              ),
      ),
    );
  }
}
