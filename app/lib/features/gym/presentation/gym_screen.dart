import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../nutrition/presentation/nutrition_providers.dart';
import '../../nutrition/presentation/nutrition_view.dart';
import '../../shell/tab_page.dart';
import '../domain/gym_models.dart';
import 'gym_labels.dart';
import 'gym_providers.dart';

enum GymTab { training, nutrition }

/// Which half of the Gym tab is showing; kept for the session so switching tabs doesn't reset it.
final gymTabProvider = StateProvider<GymTab>((ref) => GymTab.training);

class GymScreen extends ConsumerWidget {
  const GymScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tab = ref.watch(gymTabProvider);

    return TabPage(
      title: l10n.navGym,
      actions: [
        if (tab == GymTab.training)
          IconButton(
              tooltip: l10n.gymPrograms,
              onPressed: () => context.push(Routes.gymPrograms),
              icon: const Icon(Icons.list_alt_rounded)),
      ],
      onRefresh: () async {
        ref
          ..invalidate(sessionsProvider)
          ..invalidate(nutritionDayProvider);
        ref.invalidate(gymTodayProvider);
        await ref.read(gymTodayProvider.future);
      },
      slivers: [
        SliverToBoxAdapter(
          child: SegmentedButton<GymTab>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: GymTab.training,
                  label: Text(l10n.gymTabTraining),
                  icon: const Icon(Icons.fitness_center_rounded)),
              ButtonSegment(
                  value: GymTab.nutrition,
                  label: Text(l10n.gymTabNutrition),
                  icon: const Icon(Icons.restaurant_rounded)),
            ],
            selected: {tab},
            onSelectionChanged: (s) => ref.read(gymTabProvider.notifier).state = s.first,
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapLg),
        if (tab == GymTab.nutrition) ...nutritionSlivers(context, ref) else ..._trainingSlivers(context, ref),
      ],
    );
  }

  List<Widget> _trainingSlivers(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final today = ref.watch(gymTodayProvider);
    return [
      SliverToBoxAdapter(
        child: today.when(
          loading: () => const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
          error: (e, _) => EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: ''),
          data: (plan) => plan.hasProgram ? _TodayCard(plan: plan) : const _NoProgram(),
        ),
      ),
      const SliverToBoxAdapter(child: Space.gapXl),
      SliverToBoxAdapter(child: SectionHeader(title: l10n.gymSessions)),
      const _RecentSessions(),
    ];
  }
}

/// Opens a new session and goes straight to the workout screen.
Future<void> startWorkout(BuildContext context, WidgetRef ref, {String? programDayId}) async {
  try {
    final session = await ref.read(gymActionsProvider).startSession(programDayId: programDayId);
    if (context.mounted) context.push(Routes.gymWorkout(session.id));
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }
}

class _NoProgram extends ConsumerWidget {
  const _NoProgram();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return EmptyState(
      icon: Icons.fitness_center_rounded,
      title: l10n.gymToday,
      body: l10n.gymNoProgram,
      action: Column(
        children: [
          GradientButton(
            label: l10n.gymCreateProgram,
            icon: Icons.add_rounded,
            expand: false,
            onPressed: () => context.push(Routes.gymProgramNew),
          ),
          Space.gapSm,
          TextButton(onPressed: () => startWorkout(context, ref), child: Text(l10n.gymFreeWorkout)),
        ],
      ),
    );
  }
}

class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.plan});

  final TodayPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);

    return GlassCard(
      tinted: true,
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.gymToday, style: context.text.labelLarge?.copyWith(color: c.onBgMuted)),
          Text(plan.dayName!, style: context.text.headlineMedium),
          Text(plan.programName!, style: context.text.bodySmall),
          Space.gapLg,
          for (final e in plan.exercises)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: InkWell(
                onTap: () => context.push(Routes.gymExercise(e.exercise.id)),
                child: Row(
                  children: [
                    Icon(muscleIcon(e.exercise.muscle), size: 18, color: c.primary),
                    Space.gapSm,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.exercise.name, style: context.text.titleSmall),
                          if (e.suggestion != null)
                            Text(fmt.suggestion(e.suggestion!),
                                style: context.text.bodySmall?.copyWith(color: c.primary)),
                        ],
                      ),
                    ),
                    if (e.exercise.metric != Metric.duration)
                      Text(fmt.n(l10n.gymTarget(e.target.sets, e.target.repMin, e.target.repMax)),
                          style: context.text.labelMedium),
                  ],
                ),
              ),
            ),
          Space.gapMd,
          GradientButton(
            label: l10n.gymStart,
            icon: Icons.play_arrow_rounded,
            onPressed: () => startWorkout(context, ref, programDayId: plan.dayId),
          ),
          Space.gapMd,
          Text(l10n.gymOtherDay, style: context.text.labelMedium),
          Space.gapXs,
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final d in plan.days.where((d) => d.id != plan.dayId))
                ActionChip(label: Text(d.name), onPressed: () => startWorkout(context, ref, programDayId: d.id)),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.gymFreeWorkout),
                onPressed: () => startWorkout(context, ref),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms);
  }
}

class _RecentSessions extends ConsumerWidget {
  const _RecentSessions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final sessions = ref.watch(sessionsProvider);
    final controller = ref.read(sessionsProvider.notifier);
    final list = sessions.valueOrNull ?? const <SessionSummary>[];

    if (sessions.isLoading && list.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox(height: 80, child: Center(child: CircularProgressIndicator())));
    }
    if (list.isEmpty) {
      return SliverToBoxAdapter(child: GlassCard(child: Text(l10n.gymNoSessions, style: context.text.bodyMedium)));
    }
    return SliverList.separated(
      itemCount: list.length + (controller.hasMore ? 1 : 0),
      separatorBuilder: (_, __) => Space.gapSm,
      itemBuilder: (context, i) {
        if (i == list.length) {
          return TextButton(onPressed: controller.loadMore, child: Text(l10n.commonSeeAll));
        }
        final s = list[i];
        final day = Dates.parseYmd(s.date);
        return GlassCard(
          onTap: () => context.push(Routes.gymWorkout(s.id)),
          child: Row(
            children: [
              Column(
                children: [
                  Text(fmt.n(day.day), style: context.text.headlineSmall),
                  Text(l10n.monthName(day.month).characters.take(3).toString(), style: context.text.labelSmall),
                ],
              ),
              Space.gapLg,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, style: context.text.titleSmall),
                    Text(
                      [
                        fmt.n(l10n.gymExerciseCount(s.exerciseCount)),
                        if (s.durationMin != null) fmt.n(l10n.gymMinutes(s.durationMin!)),
                        '${fmt.kg(s.volumeKg)} ${l10n.gymKg}',
                      ].join(' · '),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(context.isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                  color: context.colors.onBgMuted),
            ],
          ),
        );
      },
    );
  }
}
