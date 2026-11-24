import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/entitlements/entitlement_gate.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/gym_repository.dart';
import '../../domain/gym_models.dart';
import '../gym_labels.dart';

/// One exercise in a live workout: plan, suggestion, last time, logged sets and the entry row.
class ExerciseCard extends ConsumerStatefulWidget {
  const ExerciseCard({
    super.key,
    required this.item,
    required this.progressionLocked,
    required this.onLog,
    required this.onDelete,
  });

  final SessionExercise item;
  final bool progressionLocked;
  final Future<void> Function(LoggedSet set) onLog;
  final Future<void> Function(LoggedSet set) onDelete;

  @override
  ConsumerState<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends ConsumerState<ExerciseCard> {
  late double _weight;
  late int _reps;
  late int _seconds;
  bool _warmup = false;

  /// set being edited (null = logging a new one)
  LoggedSet? _editing;
  bool _busy = false;

  SessionExercise get _item => widget.item;
  Metric get _metric => _item.exercise.metric;

  @override
  void initState() {
    super.initState();
    // start from the suggestion, else what you did last time, else the plan's minimum
    final s = _item.suggestion;
    final lastWorking = _item.previous?.sets.where((x) => !x.isWarmup).lastOrNull;
    final lastLogged = _item.sets.lastOrNull;
    _weight = lastLogged?.weightKg ?? s?.weightKg ?? lastWorking?.weightKg ?? 20;
    _reps = lastLogged?.reps ?? s?.reps ?? lastWorking?.reps ?? _item.target.repMin;
    _seconds = lastLogged?.durationSec ?? s?.durationSec ?? lastWorking?.durationSec ?? 60;
  }

  /// Plate math: half the progression step, so 1.25 kg micro-loading works for upper body.
  double get _step => (_item.target.incrementKg / 2).clamp(0.5, 5).toDouble();

  Future<void> _log() async {
    HapticFeedback.mediumImpact();
    setState(() => _busy = true);
    final working = _item.sets.where((s) => s.id != _editing?.id).length;
    final set = LoggedSet(
      id: _editing?.id ?? GymRepository.newId(),
      exerciseId: _item.exercise.id,
      setIndex: _editing?.setIndex ?? working,
      weightKg: _metric == Metric.weight_reps ? _weight : null,
      reps: _metric == Metric.duration ? null : _reps,
      durationSec: _metric == Metric.duration ? _seconds : null,
      isWarmup: _warmup,
    );
    try {
      await widget.onLog(set);
      if (mounted) setState(() => _editing = null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _edit(LoggedSet s) => setState(() {
        _editing = s;
        _weight = s.weightKg ?? _weight;
        _reps = s.reps ?? _reps;
        _seconds = s.durationSec ?? _seconds;
        _warmup = s.isWarmup;
      });

  Future<double?> _typeNumber(String label, double current, {bool decimal = true}) async {
    final controller = TextEditingController(text: decimal ? current.toString() : current.toInt().toString());
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (v) => Navigator.pop(ctx, double.tryParse(v)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text)), child: Text(ctx.l10n.commonSave))
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final t = _item.target;
    final suggestion = _item.suggestion;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.push(Routes.gymExercise(_item.exercise.id)),
                  child: Text(_item.exercise.name, style: context.text.titleMedium),
                ),
              ),
              if (_metric != Metric.duration)
                Chip(
                  label: Text(fmt.n(l10n.gymTarget(t.sets, t.repMin, t.repMax))),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide.none,
                  backgroundColor: c.tealGlass,
                ),
            ],
          ),
          if (t.notes != null) Text(t.notes!, style: context.text.bodySmall),
          Space.gapSm,
          if (suggestion != null)
            Row(
              children: [
                Icon(suggestionIcon(suggestion.kind),
                    size: 18, color: suggestion.kind == SuggestionKind.deload ? c.warning : c.primary),
                Space.gapSm,
                Expanded(
                    child: Text(fmt.suggestion(suggestion), style: context.text.labelLarge?.copyWith(color: c.onBg))),
              ],
            )
          else if (widget.progressionLocked)
            Row(children: [
              const ProBadge(),
              Space.gapSm,
              Expanded(child: Text(l10n.paywallBody, style: context.text.bodySmall))
            ]),
          if (_item.previous != null) ...[
            Space.gapXs,
            Text(l10n.gymLastTime(fmt.setsLine(_item.previous!.sets)), style: context.text.bodySmall),
          ],
          if (_item.sets.isNotEmpty) ...[
            Space.gapMd,
            for (final (i, s) in _item.sets.indexed)
              _SetRow(
                set: s,
                label: s.isWarmup ? l10n.gymWarmup : fmt.n(l10n.gymSet(i + 1)),
                editing: _editing?.id == s.id,
                onTap: () => _edit(s),
                onDelete: () => widget.onDelete(s),
              ),
          ],
          Space.gapMd,
          Row(
            children: [
              if (_metric == Metric.weight_reps) ...[
                Expanded(
                  child: _Stepper(
                    value: '${fmt.kg(_weight)} ${l10n.gymKg}',
                    onMinus: () => setState(() => _weight = (_weight - _step).clamp(0, 1000)),
                    onPlus: () => setState(() => _weight += _step),
                    onEdit: () async {
                      final v = await _typeNumber(l10n.gymWeight, _weight);
                      if (v != null && v >= 0) setState(() => _weight = (v * 4).round() / 4); // 0.25 kg grid
                    },
                  ),
                ),
                Space.gapSm,
              ],
              Expanded(
                child: _metric == Metric.duration
                    ? _Stepper(
                        value: fmt.n(l10n.gymSeconds(_seconds)),
                        onMinus: () => setState(() => _seconds = (_seconds - 5).clamp(0, 36000)),
                        onPlus: () => setState(() => _seconds += 5),
                        onEdit: () async {
                          final v = await _typeNumber(l10n.metricDuration, _seconds.toDouble(), decimal: false);
                          if (v != null && v >= 0) setState(() => _seconds = v.round());
                        },
                      )
                    : _Stepper(
                        value: '× ${fmt.n(_reps)}',
                        onMinus: () => setState(() => _reps = (_reps - 1).clamp(0, 500)),
                        onPlus: () => setState(() => _reps += 1),
                        onEdit: () async {
                          final v = await _typeNumber(l10n.gymReps, _reps.toDouble(), decimal: false);
                          if (v != null && v >= 0) setState(() => _reps = v.round());
                        },
                      ),
              ),
            ],
          ),
          Space.gapSm,
          Row(
            children: [
              FilterChip(
                  label: Text(l10n.gymWarmup), selected: _warmup, onSelected: (v) => setState(() => _warmup = v)),
              const Spacer(),
              if (_editing != null)
                TextButton(onPressed: () => setState(() => _editing = null), child: Text(l10n.commonCancel)),
              GradientButton(
                label: _editing == null ? l10n.gymLogSet : l10n.commonSave,
                icon: Icons.check_rounded,
                expand: false,
                loading: _busy,
                onPressed: _log,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SetRow extends ConsumerWidget {
  const _SetRow({required this.set, required this.label, required this.editing, this.onTap, this.onDelete});

  final LoggedSet set;
  final String label;
  final bool editing;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    return InkWell(
      onTap: onTap,
      borderRadius: Radii.brSm,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
        decoration: BoxDecoration(color: editing ? c.tealGlass : Colors.transparent, borderRadius: Radii.brSm),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              child: Text(label, style: context.text.labelMedium?.copyWith(color: set.isWarmup ? c.onBgMuted : c.onBg)),
            ),
            Expanded(child: Text(fmt.setText(set), style: context.text.titleSmall, textDirection: TextDirection.ltr)),
            Icon(Icons.check_circle_rounded, size: 18, color: c.success),
            if (onDelete != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: Icon(Icons.close_rounded, size: 18, color: c.onBgMuted),
              ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onMinus, required this.onPlus, required this.onEdit});

  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(color: c.glass, borderRadius: Radii.brPill, border: Border.all(color: c.glassBorder)),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              HapticFeedback.selectionClick();
              onMinus();
            },
            icon: const Icon(Icons.remove_rounded),
          ),
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Text(value,
                  textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: context.text.titleMedium),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              HapticFeedback.selectionClick();
              onPlus();
            },
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
