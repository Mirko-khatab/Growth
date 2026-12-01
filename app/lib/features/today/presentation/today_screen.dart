import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../habits/domain/habit.dart';
import '../../habits/presentation/habits_providers.dart';
import '../../habits/presentation/widgets/habit_card.dart';
import '../../journal/journal_screens.dart';
import '../../medications/domain/medication.dart';
import '../../medications/presentation/dose_tile.dart';
import '../../medications/presentation/medication_editor_sheet.dart';
import '../../medications/presentation/medications_providers.dart';
import '../../shell/tab_page.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../tasks/presentation/widgets/day_task_list.dart';
import '../../tasks/presentation/widgets/quick_add_bar.dart';
import '../../tasks/presentation/widgets/task_editor_sheet.dart';

/// Just today, in one list: how far along you are, medicines to take, tasks, habits, and a line of
/// reflection. Planning ahead lives in the Planner tab; reports and settings in Me.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final today = Dates.today();
    final doses = ref.watch(dosesProvider(today));
    final tasks = ref.watch(dayTasksProvider(today)).valueOrNull ?? const <TaskItem>[];
    final habits = ref.watch(habitsControllerProvider).valueOrNull ?? const <Habit>[];
    final nothing = doses.isEmpty && tasks.isEmpty && habits.isEmpty;

    return TabPage(
      title: l10n.navToday,
      onRefresh: () async {
        ref
          ..invalidate(dayTasksProvider(today))
          ..invalidate(habitsControllerProvider);
        await ref.read(habitsControllerProvider.future);
      },
      slivers: [
        const SliverToBoxAdapter(child: _Greeting()),
        const SliverToBoxAdapter(child: Space.gapLg),
        if (nothing)
          const SliverToBoxAdapter(child: _ClearDay())
        else
          SliverToBoxAdapter(child: _Progress(doses: doses, tasks: tasks, habits: habits)),

        // medicines
        if (doses.isNotEmpty) ...[
          const SliverToBoxAdapter(child: Space.gapXl),
          SliverToBoxAdapter(
            child: SectionHeader(
              title: l10n.todayMedicines,
              trailing: IconButton(
                tooltip: l10n.medsTitle,
                onPressed: () => context.push(Routes.medications),
                icon: const Icon(Icons.tune_rounded),
              ),
            ),
          ),
          SliverList.separated(
            itemCount: doses.length,
            separatorBuilder: (_, __) => Space.gapSm,
            itemBuilder: (_, i) => DoseTile(key: ValueKey('${doses[i].medication.id}${doses[i].time}'), dose: doses[i]),
          ),
        ],

        // tasks
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: l10n.todayTasks)),
        SliverToBoxAdapter(child: QuickAddBar(key: ValueKey(today), date: today)),
        const SliverToBoxAdapter(child: Space.gapMd),
        DayTaskSliver(date: today),

        // habits
        if (habits.isNotEmpty) ...[
          const SliverToBoxAdapter(child: Space.gapXl),
          SliverToBoxAdapter(child: SectionHeader(title: l10n.todayHabits)),
          _TodayHabits(habits: habits),
        ],

        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: JournalCard(date: today)),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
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
        // a guest has no name: drop the dangling comma
        Text(greeting.replaceAll(RegExp(r'[,،]\s*$'), '').trim(), style: context.text.headlineMedium),
      ],
    ).animate().fadeIn(duration: 400.ms);
  }
}

/// "4 of 7 done today" across medicines, tasks and build habits.
class _Progress extends ConsumerWidget {
  const _Progress({required this.doses, required this.tasks, required this.habits});

  final List<Dose> doses;
  final List<TaskItem> tasks;
  final List<Habit> habits;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final build = habits.where((h) => !h.isQuit && h.stats.todayStatus != 'not_scheduled');
    final total = doses.length + tasks.length + build.length;
    final done = doses.where((d) => d.status != DoseStatus.pending).length +
        tasks.where((t) => t.done).length +
        build.where((h) => h.stats.isHandledToday).length;
    if (total == 0) return const SizedBox.shrink();
    final all = done == total;

    return GlassCard(
      tinted: all,
      child: Row(
        children: [
          ProgressRing(
            progress: done / total,
            size: 56,
            child: Text(fmt.n('${(100 * done / total).round()}%'), style: context.text.labelMedium),
          ),
          Space.gapLg,
          Expanded(
            child: Text(
              all ? '🎉 ${l10n.todayAllDone}' : fmt.n(l10n.todayProgress(done, total)),
              style: context.text.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Nothing at all today: three big, obvious ways to start.
class _ClearDay extends StatelessWidget {
  const _ClearDay();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget button(IconData icon, String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: OutlinedButton.icon(
            onPressed: onTap,
            icon: Icon(icon),
            label: Text(label),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
        );
    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('☀️', style: TextStyle(fontSize: 40), textAlign: TextAlign.center),
          Space.gapSm,
          Text(l10n.todayClear, style: context.text.titleLarge, textAlign: TextAlign.center),
          Text(l10n.todayClearBody, style: context.text.bodySmall, textAlign: TextAlign.center),
          Space.gapMd,
          button(Icons.check_circle_outline_rounded, l10n.addTask,
              () => showTaskEditor(context, initial: TaskDraft(dueDate: Dates.today()))),
          button(Icons.medication_outlined, l10n.addMedicine, () => showMedicationEditor(context)),
          button(Icons.local_fire_department_outlined, l10n.addHabit, () => context.push(Routes.habitNew)),
        ],
      ),
    );
  }
}

class _TodayHabits extends StatelessWidget {
  const _TodayHabits({required this.habits});

  final List<Habit> habits;

  static int _rank(String status) => switch (status) {
        'pending' => 0,
        'clean' || 'relapse' => 1,
        _ => 2,
      };

  @override
  Widget build(BuildContext context) {
    // what's left to do first
    final sorted = [...habits]..sort((a, b) => _rank(a.stats.todayStatus).compareTo(_rank(b.stats.todayStatus)));
    return SliverList.separated(
      itemCount: sorted.length,
      separatorBuilder: (_, __) => Space.gapMd,
      itemBuilder: (_, i) => HabitCard(key: ValueKey(sorted[i].id), habit: sorted[i]),
    );
  }
}
