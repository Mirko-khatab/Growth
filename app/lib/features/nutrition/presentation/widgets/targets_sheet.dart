import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/entitlements/entitlements.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../data/nutrition_repository.dart';
import '../../domain/nutrition_models.dart';
import '../nutrition_providers.dart';

/// Daily calorie / macro / water / step targets. Macro targets are Pro.
Future<void> showTargetsSheet(BuildContext context) => showFrostedSheet(context, const _TargetsSheet());

class _TargetsSheet extends ConsumerStatefulWidget {
  const _TargetsSheet();

  @override
  ConsumerState<_TargetsSheet> createState() => _TargetsSheetState();
}

class _TargetsSheetState extends ConsumerState<_TargetsSheet> {
  final _form = GlobalKey<FormState>();
  final _c = {
    for (final k in ['kcal', 'protein', 'carbs', 'fat', 'water', 'steps']) k: TextEditingController()
  };
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    ref.read(nutritionRepositoryProvider).targets().then((t) {
      if (!mounted) return;
      setState(() {
        _c['kcal']!.text = '${t.kcal}';
        _c['protein']!.text = t.proteinG?.toString() ?? '';
        _c['carbs']!.text = t.carbsG?.toString() ?? '';
        _c['fat']!.text = t.fatG?.toString() ?? '';
        _c['water']!.text = '${t.waterMl}';
        _c['steps']!.text = '${t.steps}';
        _loaded = true;
      });
    });
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _int(String key) => int.tryParse(_c[key]!.text.trim());

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(nutritionActionsProvider).setTargets(Targets(
            kcal: _int('kcal')!,
            proteinG: _int('protein'),
            carbsG: _int('carbs'),
            fatG: _int('fat'),
            waterMl: _int('water')!,
            steps: _int('steps')!,
          ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final macros = (ref.watch(entitlementsProvider).valueOrNull ?? Entitlements.guest).can(Feature.nutritionMacros);

    Widget field(String key, String label, {bool required = true, bool enabled = true}) => TextFormField(
          controller: _c[key],
          enabled: enabled,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: label, isDense: true),
          validator: (v) {
            final empty = v == null || v.trim().isEmpty;
            if (empty) return required ? l10n.validationNumber : null;
            return int.tryParse(v.trim()) == null ? l10n.validationNumber : null;
          },
        );

    return Form(
      key: _form,
      child: FrostedSheet(
        title: l10n.nutTargets,
        children: !_loaded
            ? [const Center(child: CircularProgressIndicator())]
            : [
                field('kcal', l10n.nutTargetKcal),
                Space.gapMd,
                Row(
                  children: [
                    Expanded(child: field('protein', l10n.nutProtein, required: false, enabled: macros)),
                    Space.gapSm,
                    Expanded(child: field('carbs', l10n.nutCarbs, required: false, enabled: macros)),
                    Space.gapSm,
                    Expanded(child: field('fat', l10n.nutFat, required: false, enabled: macros)),
                  ],
                ),
                Space.gapMd,
                Row(
                  children: [
                    Expanded(child: field('water', l10n.nutTargetWater)),
                    Space.gapSm,
                    Expanded(child: field('steps', l10n.nutTargetSteps)),
                  ],
                ),
                Space.gapXl,
                GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
              ],
      ),
    );
  }
}
