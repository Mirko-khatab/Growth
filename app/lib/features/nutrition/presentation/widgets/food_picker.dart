import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/nutrition_models.dart';
import '../nutrition_labels.dart';
import '../nutrition_providers.dart';

/// Search the food library (or create a food) and return the choice.
Future<FoodItem?> showFoodPicker(BuildContext context) => showFrostedSheet<FoodItem>(context, const _FoodPicker());

/// The whole "add food" flow: pick → servings & meal → logged.
Future<void> logFoodFlow(BuildContext context, WidgetRef ref, {required String date, Meal? meal}) async {
  final food = await showFoodPicker(context);
  if (food == null || !context.mounted) return;
  final choice = await showDialog<(double, Meal)>(
      context: context, builder: (_) => _ServingsDialog(food: food, meal: meal ?? mealForNow()));
  if (choice == null || !context.mounted) return;
  try {
    await ref.read(nutritionActionsProvider).logFood(date, choice.$2, food, choice.$1);
    HapticFeedback.lightImpact();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }
}

/// Just a name and calories — for meals out where nobody knows the macros.
Future<void> quickAddFlow(BuildContext context, WidgetRef ref, {required String date, Meal? meal}) async {
  final l10n = context.l10n;
  final name = TextEditingController();
  final kcal = TextEditingController();
  var selected = meal ?? mealForNow();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(l10n.nutQuickAdd),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, autofocus: true, decoration: InputDecoration(labelText: l10n.nutFoodName)),
            Space.gapMd,
            TextField(
              controller: kcal,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l10n.nutTargetKcal, suffixText: 'kcal'),
            ),
            Space.gapMd,
            DropdownButtonFormField<Meal>(
              initialValue: selected,
              items: [for (final m in Meal.values) DropdownMenuItem(value: m, child: Text(l10n.meal(m)))],
              onChanged: (m) => setState(() => selected = m ?? selected),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonSave)),
        ],
      ),
    ),
  );
  final title = name.text.trim();
  final calories = double.tryParse(kcal.text.trim());
  name.dispose();
  kcal.dispose();
  if (ok != true || title.isEmpty || calories == null || !context.mounted) return;
  try {
    await ref.read(nutritionActionsProvider).logQuick(date, selected, title, calories);
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
  }
}

class _FoodPicker extends ConsumerStatefulWidget {
  const _FoodPicker();

  @override
  ConsumerState<_FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends ConsumerState<_FoodPicker> {
  String _query = '';

  Future<void> _create() async {
    final l10n = context.l10n;
    final c = {
      for (final k in ['name', 'serving', 'kcal', 'p', 'c', 'f']) k: TextEditingController()
    };
    c['name']!.text = _query;
    Widget numField(String key, String label) => Expanded(
          child: TextField(
            controller: c[key],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.nutNewFood),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: c['name'], autofocus: true, decoration: InputDecoration(labelText: l10n.nutFoodName)),
              TextField(
                  controller: c['serving'],
                  decoration: InputDecoration(labelText: l10n.nutServingName, hintText: l10n.nutServingHint)),
              Space.gapSm,
              Row(children: [numField('kcal', 'kcal')]),
              Space.gapSm,
              Row(children: [
                numField('p', l10n.nutProtein),
                Space.gapSm,
                numField('c', l10n.nutCarbs),
                Space.gapSm,
                numField('f', l10n.nutFat)
              ]),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.commonSave)),
        ],
      ),
    );
    double numOf(String k) => double.tryParse(c[k]!.text.trim()) ?? 0;
    final name = c['name']!.text.trim();
    final serving = c['serving']!.text.trim();
    final kcal = double.tryParse(c['kcal']!.text.trim());
    final values = (p: numOf('p'), c: numOf('c'), f: numOf('f'));
    for (final ctrl in c.values) {
      ctrl.dispose();
    }
    if (ok != true || name.isEmpty || serving.isEmpty || kcal == null) return;
    try {
      final food = await ref.read(nutritionActionsProvider).createFood(
            name: name,
            serving: serving,
            kcal: kcal,
            proteinG: values.p,
            carbsG: values.c,
            fatG: values.f,
          );
      if (mounted) Navigator.pop(context, food);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final foods = ref.watch(foodsProvider).valueOrNull ?? const <FoodItem>[];
    final q = _query.trim().toLowerCase();
    final matches = q.isEmpty ? foods : foods.where((f) => f.name.toLowerCase().contains(q)).toList();

    return FrostedSheet(
      title: l10n.nutAddFood,
      actions: [IconButton(tooltip: l10n.nutNewFood, onPressed: _create, icon: const Icon(Icons.add_rounded))],
      children: [
        TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(hintText: l10n.nutSearchFoods, prefixIcon: const Icon(Icons.search_rounded)),
        ),
        Space.gapSm,
        for (final f in matches)
          ListTile(
            title: Text(f.name),
            subtitle: Text(f.serving),
            trailing: Text(fmt.n(l10n.nutKcalValue(fmt.decimal(f.kcal))), style: context.text.labelLarge),
            onTap: () => Navigator.pop(context, f),
          ),
        if (matches.isEmpty)
          ListTile(leading: const Icon(Icons.add_circle_outline_rounded), title: Text(l10n.nutNewFood), onTap: _create),
      ],
    );
  }
}

class _ServingsDialog extends ConsumerStatefulWidget {
  const _ServingsDialog({required this.food, required this.meal});

  final FoodItem food;
  final Meal meal;

  @override
  ConsumerState<_ServingsDialog> createState() => _ServingsDialogState();
}

class _ServingsDialogState extends ConsumerState<_ServingsDialog> {
  late double _servings = 1;
  late Meal _meal = widget.meal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    return AlertDialog(
      title: Text(widget.food.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.food.serving, style: context.text.bodySmall),
          Space.gapMd,
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                onPressed: _servings > 0.5 ? () => setState(() => _servings -= 0.5) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              SizedBox(
                width: 96,
                child:
                    Text('× ${fmt.decimal(_servings)}', textAlign: TextAlign.center, style: context.text.headlineSmall),
              ),
              IconButton.filledTonal(
                  onPressed: () => setState(() => _servings += 0.5), icon: const Icon(Icons.add_rounded)),
            ],
          ),
          Space.gapSm,
          Text(fmt.n(l10n.nutKcalValue(fmt.decimal(widget.food.kcal * _servings))), style: context.text.titleMedium),
          Space.gapMd,
          SegmentedButton<Meal>(
            showSelectedIcon: false,
            segments: [
              for (final m in Meal.values) ButtonSegment(value: m, icon: Icon(mealIcon(m)), tooltip: l10n.meal(m))
            ],
            selected: {_meal},
            onSelectionChanged: (s) => setState(() => _meal = s.first),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonCancel)),
        TextButton(onPressed: () => Navigator.pop(context, (_servings, _meal)), child: Text(l10n.commonAdd)),
      ],
    );
  }
}
