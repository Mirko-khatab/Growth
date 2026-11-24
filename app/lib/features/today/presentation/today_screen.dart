import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/entitlements/entitlement_gate.dart';
import '../../../core/entitlements/entitlements.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../goals/domain/goal.dart';
import '../../goals/presentation/goals_providers.dart';
import '../../goals/presentation/widgets/goal_card.dart';
import '../../habits/domain/habit.dart';
import '../../habits/presentation/habits_providers.dart';
import '../../habits/presentation/widgets/habit_card.dart';
import '../../journal/journal_screens.dart';
import '../../reviews/reviews_data.dart';
import '../../reviews/today_snapshot.dart';
import '../../shell/tab_page.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../tasks/presentation/widgets/quick_add_bar.dart';
import '../../tasks/presentation/widgets/task_tile.dart';
import '../../tasks/presentation/widgets/week_strip.dart';

/// The daily planner: week strip → goals → the selected day's tasks → habits (today) → reflection.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selected = ref.watch(selectedDateProvider);
    final date = Dates.ymd(selected);
    final isToday = selected == Dates.dateOnly(DateTime.now());

    return TabPage(
      title: l10n.navToday,
      actions: [
        IconButton(
            tooltip: l10n.reviewTitle,
            onPressed: () => context.push(Routes.review),
            icon: const Icon(Icons.insights_rounded)),
      ],
      onRefresh: () async {
        ref
          ..invalidate(dayTasksProvider(date))
          ..invalidate(goalsProvider(GoalStatus.active))
          ..invalidate(weekSummaryProvider)
          ..invalidate(dashboardProvider);
        ref.invalidate(habitsControllerProvider);
        await ref.read(habitsControllerProvider.future);
      },
      slivers: [
        const SliverToBoxAdapter(child: _Greeting()),
        const SliverToBoxAdapter(child: Space.gapLg),
        const SliverToBoxAdapter(child: WeekStrip()),
        const SliverToBoxAdapter(child: Space.gapLg),
        if (isToday) ...[
          const SliverToBoxAdapter(child: TodaySnapshot()),
          const SliverToBoxAdapter(child: Space.gapXl)
        ],
        const _GoalsCarousel(),
        _TasksHeader(date: date),
        SliverToBoxAdapter(child: QuickAddBar(key: ValueKey(date), date: date)),
        const SliverToBoxAdapter(child: Space.gapMd),
        _DayTasks(date: date),
        if (isToday) const _TodayHabits(),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: JournalCard(date: date)),
        const SliverToBoxAdapter(child: Space.gapXl),
        const SliverToBoxAdapter(child: EntitlementGate(feature: Feature.reportsAdvanced, child: SizedBox.shrink())),
      ],
    );
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final name = ref.watch(authControllerProvider.select((a) => a.valueOrNull?.displayName ?? ''));
    final now = DateTime.now();
    final greeting = switch (now.hour) {
      < 12 => l10n.greetingMorning(name),
      < 18 => l10n.greetingAfternoon(name),
      _ => l10n.greetingEvening(name),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(fmt.n('${l10n.weekdayName(now.weekday)} · ${l10n.dayMonth(now)}'), style: context.text.labelMedium),
        Text(greeting, style: context.text.headlineMedium),
      ],
    ).animate().fadeIn(duration: 400.ms);
  }
}

class _GoalsCarousel extends ConsumerWidget {
  const _GoalsCarousel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider(GoalStatus.active)).valueOrNull ?? const <Goal>[];
    if (goals.isEmpty) return const SliverToBoxAdapter();
    final l10n = context.l10n;

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: l10n.goalsTitle,
            trailing: TextButton(onPressed: () => context.push(Routes.goals), child: Text(l10n.commonSeeAll)),
          ),
          SizedBox(
            height: 140,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: goals.length,
              separatorBuilder: (_, __) => Space.gapMd,
              itemBuilder: (_, i) => SizedBox(width: 150, child: GoalCard(goal: goals[i], compact: true)),
            ),
          ),
          Space.gapXl,
        ],
      ),
    );
  }
}

class _TasksHeader extends ConsumerWidget {
  const _TasksHeader({required this.date});

  final String date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    final l10n = context.l10n;
    // select: only rebuild when the counts change, not on every list update
    final (done, total) = ref.watch(dayTasksProvider(date).select((s) {
      final list = s.valueOrNull ?? const [];
      return (list.where((t) => t.done).length, list.length);
    }));

    return SliverToBoxAdapter(
      child: SectionHeader(
        title: l10n.tasksTitle,
        trailing: total == 0 ? null : Text(fmt.n(l10n.summaryRate(done, total)), style: context.text.labelMedium),
      ),
    );
  }
}

class _DayTasks extends ConsumerWidget {
  const _DayTasks({required this.date});

  final String date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tasks = ref.watch(dayTasksProvider(date));

    return tasks.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(Space.xl), child: Center(child: CircularProgressIndicator())),
      ),
      error: (_, __) => const SliverToBoxAdapter(),
      data: (list) {
        if (list.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Text(l10n.tasksEmptyDay, style: context.text.bodySmall, textAlign: TextAlign.center),
            ),
          );
        }
        final allDone = list.every((t) => t.done);
        return SliverList.separated(
          itemCount: list.length + (allDone ? 1 : 0),
          separatorBuilder: (_, __) => Space.gapSm,
          itemBuilder: (context, i) {
            if (i == list.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Text('🎉 ${l10n.tasksAllDone}', style: context.text.titleSmall, textAlign: TextAlign.center),
              ).animate().fadeIn().scaleXY(begin: 0.9, end: 1);
            }
            return TaskTile(
              key: ValueKey(list[i].id),
              task: list[i],
              list: () => ref.read(dayTasksProvider(date).notifier),
            );
          },
        );
      },
    );
  }
}

class _TodayHabits extends ConsumerWidget {
  const _TodayHabits();

  static int _rank(String status) => switch (status) {
        'pending' => 0,
        'clean' || 'relapse' => 1,
        _ => 2,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(habitsControllerProvider).valueOrNull ?? const <Habit>[];
    if (habits.isEmpty) return const SliverToBoxAdapter();
    // what's left to do first
    final sorted = [...habits]..sort((a, b) => _rank(a.stats.todayStatus).compareTo(_rank(b.stats.todayStatus)));

    return SliverMainAxisGroup(
      slivers: [
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: context.l10n.todayStreaks)),
        SliverList.separated(
          itemCount: sorted.length,
          separatorBuilder: (_, __) => Space.gapMd,
          itemBuilder: (_, i) => HabitCard(key: ValueKey(sorted[i].id), habit: sorted[i]),
        ),
      ],
    );
  }
}
