import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../domain/gym_models.dart';
import '../gym_labels.dart';
import '../gym_providers.dart';

const _muscles = ['chest', 'back', 'shoulders', 'legs', 'arms', 'core', 'cardio', 'full_body'];

/// Pick an exercise from the library (search + muscle filter), or create a custom one.
Future<ExerciseInfo?> showExercisePicker(BuildContext context) =>
    showFrostedSheet<ExerciseInfo>(context, const _ExercisePicker());

class _ExercisePicker extends ConsumerStatefulWidget {
  const _ExercisePicker();

  @override
  ConsumerState<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends ConsumerState<_ExercisePicker> {
  String _query = '';
  String? _muscle;

  Future<void> _create() async {
    final l10n = context.l10n;
    final name = TextEditingController(text: _query);
    var muscle = _muscle ?? 'chest';
    var metric = Metric.weight_reps;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.gymNewExercise),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  autofocus: true,
                  maxLength: 80,
                  decoration: InputDecoration(labelText: l10n.gymExerciseName)),
              DropdownButtonFormField<String>(
                initialValue: muscle,
                items: [for (final m in _muscles) DropdownMenuItem(value: m, child: Text(l10n.muscle(m)))],
                onChanged: (v) => setState(() => muscle = v ?? muscle),
              ),
              Space.gapMd,
              DropdownButtonFormField<Metric>(
                initialValue: metric,
                decoration: InputDecoration(labelText: l10n.gymMetric),
                items: [for (final m in Metric.values) DropdownMenuItem(value: m, child: Text(l10n.metric(m)))],
                onChanged: (v) => setState(() => metric = v ?? metric),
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
    final text = name.text.trim();
    name.dispose();
    if (ok != true || text.isEmpty) return;
    try {
      final created = await ref.read(gymActionsProvider).createExercise(name: text, muscle: muscle, metric: metric);
      if (mounted) Navigator.pop(context, created);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = ref.watch(exerciseLibraryProvider).valueOrNull ?? const <ExerciseInfo>[];
    final q = _query.trim().toLowerCase();
    final matches = library
        .where((e) => (_muscle == null || e.muscle == _muscle) && (q.isEmpty || e.name.toLowerCase().contains(q)))
        .toList();

    return FrostedSheet(
      title: l10n.gymAddExercise,
      actions: [IconButton(tooltip: l10n.gymNewExercise, onPressed: _create, icon: const Icon(Icons.add_rounded))],
      children: [
        TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(hintText: l10n.gymSearchExercises, prefixIcon: const Icon(Icons.search_rounded)),
        ),
        Space.gapMd,
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            for (final m in _muscles)
              ChoiceChip(
                label: Text(l10n.muscle(m)),
                selected: _muscle == m,
                onSelected: (sel) => setState(() => _muscle = sel ? m : null),
              ),
          ],
        ),
        Space.gapMd,
        for (final e in matches)
          ListTile(
            leading: Icon(muscleIcon(e.muscle), color: context.colors.primary),
            title: Text(e.name),
            subtitle: Text('${l10n.muscle(e.muscle)} · ${l10n.metric(e.metric)}'),
            onTap: () => Navigator.pop(context, e),
          ),
        if (matches.isEmpty)
          ListTile(
            leading: const Icon(Icons.add_circle_outline_rounded),
            title: Text(l10n.gymNewExercise),
            subtitle: _query.isEmpty ? null : Text(_query),
            onTap: _create,
          ),
      ],
    );
  }
}
