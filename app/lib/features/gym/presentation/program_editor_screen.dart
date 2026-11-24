import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../domain/gym_models.dart';
import 'gym_providers.dart';
import 'widgets/exercise_picker.dart';

/// Type in the coach's plan: days, and for each exercise its sets, rep range, rest and step.
class ProgramEditorScreen extends ConsumerStatefulWidget {
  const ProgramEditorScreen({super.key, this.programId});

  final String? programId;

  @override
  ConsumerState<ProgramEditorScreen> createState() => _ProgramEditorScreenState();
}

class _ProgramEditorScreenState extends ConsumerState<ProgramEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final Program _program;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.programId == null
        ? null
        : ref.read(programsProvider).valueOrNull?.where((p) => p.id == widget.programId).firstOrNull;
    _program = existing?.copy() ?? Program(days: [ProgramDay(name: 'A')]);
  }

  Future<void> _addExercise(ProgramDay day) async {
    final exercise = await showExercisePicker(context);
    if (exercise != null) setState(() => day.exercises.add(PlannedExercise(exercise: exercise)));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(gymActionsProvider).saveProgram(_program);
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

    return Scaffold(
      appBar: AppBar(title: Text(_program.id == null ? l10n.gymProgramNew : l10n.gymProgramEdit)),
      body: AmbientBackground(
        animate: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                Space.page, Space.md, Space.page, Space.xxxl + MediaQuery.paddingOf(context).bottom),
            children: [
              TextFormField(
                initialValue: _program.name,
                maxLength: 80,
                decoration:
                    InputDecoration(labelText: l10n.gymProgramName, hintText: l10n.gymProgramNameHint, counterText: ''),
                onChanged: (v) => _program.name = v,
                validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
              ),
              Space.gapLg,
              for (final (i, day) in _program.days.indexed) ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              key: ObjectKey(day),
                              initialValue: day.name,
                              maxLength: 60,
                              decoration: InputDecoration(
                                  labelText: l10n.gymDayName, hintText: l10n.gymDayNameHint, counterText: ''),
                              onChanged: (v) => day.name = v,
                              validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
                            ),
                          ),
                          if (_program.days.length > 1)
                            IconButton(
                              onPressed: () => setState(() => _program.days.removeAt(i)),
                              icon: Icon(Icons.delete_outline, color: c.danger),
                            ),
                        ],
                      ),
                      for (final (j, e) in day.exercises.indexed)
                        _PlannedRow(
                          key: ObjectKey(e),
                          planned: e,
                          onRemove: () => setState(() => day.exercises.removeAt(j)),
                          onMoveUp: j == 0
                              ? null
                              : () => setState(() => day.exercises.insert(j - 1, day.exercises.removeAt(j))),
                        ),
                      Space.gapSm,
                      OutlinedButton.icon(
                        onPressed: () => _addExercise(day),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(l10n.gymAddExercise),
                      ),
                    ],
                  ),
                ),
                Space.gapMd,
              ],
              if (_program.days.length < 14)
                TextButton.icon(
                  onPressed: () => setState(
                      () => _program.days.add(ProgramDay(name: String.fromCharCode(65 + _program.days.length)))),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.gymAddDay),
                ),
              Space.gapXl,
              GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

/// One planned exercise: name + compact number fields.
class _PlannedRow extends StatelessWidget {
  const _PlannedRow({super.key, required this.planned, required this.onRemove, this.onMoveUp});

  final PlannedExercise planned;
  final VoidCallback onRemove;
  final VoidCallback? onMoveUp;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final weighted = planned.exercise.metric == Metric.weight_reps;

    Widget field(String label, String initial, void Function(String) onChanged,
            {String? Function(String?)? validator}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: TextFormField(
              initialValue: initial,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              decoration:
                  InputDecoration(labelText: label, isDense: true, contentPadding: const EdgeInsets.all(Space.sm)),
              onChanged: onChanged,
              validator: validator,
            ),
          ),
        );

    String? positive(String? v) => (int.tryParse(v ?? '') ?? 0) > 0 ? null : l10n.validationNumber;

    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(planned.exercise.name, style: context.text.titleSmall)),
              if (onMoveUp != null)
                IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: onMoveUp,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18)),
              IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded, size: 18)),
            ],
          ),
          Row(
            children: [
              field(l10n.gymSets, '${planned.sets}', (v) => planned.sets = int.tryParse(v) ?? planned.sets,
                  validator: positive),
              if (planned.exercise.metric != Metric.duration) ...[
                field(l10n.gymRepMin, '${planned.repMin}', (v) => planned.repMin = int.tryParse(v) ?? planned.repMin,
                    validator: positive),
                field(
                  l10n.gymRepMax,
                  '${planned.repMax}',
                  (v) => planned.repMax = int.tryParse(v) ?? planned.repMax,
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) >= planned.repMin ? null : l10n.validationNumber,
                ),
              ],
              field(l10n.gymRest, planned.restSeconds?.toString() ?? '', (v) => planned.restSeconds = int.tryParse(v)),
              if (weighted)
                field(l10n.gymIncrement, planned.incrementKg?.toString() ?? '',
                    (v) => planned.incrementKg = double.tryParse(v)),
            ],
          ),
        ],
      ),
    );
  }
}
