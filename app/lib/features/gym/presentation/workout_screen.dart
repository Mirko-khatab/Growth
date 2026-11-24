import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/formatters.dart';
import '../domain/gym_models.dart';
import 'gym_providers.dart';
import 'widgets/exercise_card.dart';
import 'widgets/exercise_picker.dart';

/// The live workout: one card per exercise, a running clock, and a rest timer between sets.
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  static const _defaultRest = 90;

  Timer? _ticker;
  DateTime? _restUntil;
  int _restTotal = _defaultRest;

  @override
  void initState() {
    super.initState();
    // one 1 Hz ticker drives both the elapsed clock and the rest countdown
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_restUntil != null && DateTime.now().isAfter(_restUntil!)) {
        HapticFeedback.heavyImpact();
        _restUntil = null;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  WorkoutController get _controller => ref.read(workoutProvider(widget.sessionId).notifier);

  Future<void> _log(SessionExercise item, LoggedSet set) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await _controller.logSet(set);
      if (!set.isWarmup) {
        _restTotal = item.target.restSeconds ?? _defaultRest;
        setState(() => _restUntil = DateTime.now().add(Duration(seconds: _restTotal)));
      }
      if ((result.prE1rm || result.prWeight) && mounted) {
        await showCelebration(
          context,
          title: result.prWeight ? l10n.gymPrWeight : l10n.gymPrE1rm,
          body: item.exercise.name,
          hero: Icon(Icons.emoji_events_rounded, size: 96, color: context.colors.fireStart),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  Future<void> _delete(LoggedSet set) async {
    try {
      await _controller.deleteSet(set);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  Future<void> _addExercise() async {
    final exercise = await showExercisePicker(context);
    if (exercise == null) return;
    _controller.addExercise(
      exercise,
      Target(sets: 3, repMin: 8, repMax: 12, incrementKg: exercise.muscle == 'legs' ? 5 : 2.5),
    );
  }

  Future<void> _finish() async {
    final l10n = context.l10n;
    try {
      await _controller.finish();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.gymFinished)));
      Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final session = ref.watch(workoutProvider(widget.sessionId));

    return session.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
          appBar: AppBar(), body: EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: '')),
      data: (s) {
        final elapsed = (s.endedAt ?? DateTime.now()).difference(s.startedAt);
        final restLeft = _restUntil?.difference(DateTime.now());
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name),
                Text(
                  fmt.n('${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}'),
                  style: context.text.labelMedium,
                ),
              ],
            ),
            actions: [
              if (!s.isFinished)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: Space.md),
                  child: FilledButton(onPressed: _finish, child: Text(l10n.gymFinish)),
                ),
            ],
          ),
          floatingActionButton: s.isFinished
              ? null
              : FloatingActionButton.extended(
                  onPressed: _addExercise,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n.gymAddExercise),
                ),
          body: AmbientBackground(
            animate: false,
            child: Column(
              children: [
                if (restLeft != null && !restLeft.isNegative)
                  _RestBanner(
                    left: restLeft,
                    total: _restTotal,
                    onSkip: () => setState(() => _restUntil = null),
                  ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                    itemCount: s.exercises.length,
                    separatorBuilder: (_, __) => Space.gapMd,
                    itemBuilder: (_, i) {
                      final item = s.exercises[i];
                      return ExerciseCard(
                        key: ValueKey(item.exercise.id),
                        item: item,
                        progressionLocked: s.progressionLocked,
                        onLog: (set) => _log(item, set),
                        onDelete: _delete,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RestBanner extends ConsumerWidget {
  const _RestBanner({required this.left, required this.total, required this.onSkip});

  final Duration left;
  final int total;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    final seconds = left.inSeconds + 1;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, 0),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      decoration: BoxDecoration(color: c.tealGlass, borderRadius: Radii.brLg),
      child: Row(
        children: [
          ProgressRing(
              progress: seconds / total,
              size: 40,
              stroke: 4,
              child: Icon(Icons.timer_rounded, size: 18, color: c.primary)),
          Space.gapMd,
          Expanded(
            child: Text(
              '${context.l10n.gymRestTimer} · ${fmt.n('${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}')}',
              style: context.text.titleMedium,
            ),
          ),
          TextButton(onPressed: onSkip, child: Text(context.l10n.gymSkip)),
        ],
      ),
    );
  }
}
