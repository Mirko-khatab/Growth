import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/formatters.dart';
import '../shell/tab_page.dart';
import '../tasks/domain/task.dart';
import '../tasks/presentation/tasks_providers.dart';
import '../tasks/presentation/widgets/day_task_list.dart';
import '../tasks/presentation/widgets/quick_add_bar.dart';
import '../tasks/presentation/widgets/task_editor_sheet.dart';
import '../tasks/presentation/widgets/task_tile.dart';
import '../tasks/presentation/widgets/week_strip.dart';

/// Plan ahead: pick a day in the week strip, add tasks (with a time and a reminder), and keep
/// undated ideas under "Someday". The report (internet + account) lives behind the chart icon.
class PlannerScreen extends ConsumerWidget {
  const PlannerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final selected = ref.watch(selectedDateProvider);
    final date = Dates.ymd(selected);
    final (done, total) = ref.watch(dayTasksProvider(date).select((s) {
      final list = s.valueOrNull ?? const [];
      return (list.where((t) => t.done).length, list.length);
    }));

    return TabPage(
      title: l10n.navPlanner,
      actions: [
        IconButton(
          tooltip: l10n.plannerReport,
          onPressed: () => context.push(Routes.plannerReport),
          icon: const Icon(Icons.insights_rounded),
        ),
        IconButton(
          tooltip: l10n.addTask,
          onPressed: () => showTaskEditor(context, initial: TaskDraft(dueDate: date)),
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ],
      slivers: [
        const SliverToBoxAdapter(child: WeekStrip()),
        const SliverToBoxAdapter(child: Space.gapLg),
        SliverToBoxAdapter(
          child: SectionHeader(
            title: fmt.n('${l10n.weekdayName(selected.weekday)} · ${l10n.dayMonth(selected)}'),
            trailing: total == 0 ? null : Text(fmt.n(l10n.summaryRate(done, total)), style: context.text.labelMedium),
          ),
        ),
        SliverToBoxAdapter(child: QuickAddBar(key: ValueKey(date), date: date)),
        const SliverToBoxAdapter(child: Space.gapMd),
        DayTaskSliver(date: date, emptyText: l10n.tasksEmptyDay),
        const SliverToBoxAdapter(child: Space.gapXl),
        const _Someday(),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

class _Someday extends ConsumerWidget {
  const _Someday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tasks = ref.watch(inboxProvider).valueOrNull ?? const <TaskItem>[];
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SectionHeader(
            title: l10n.plannerSomeday,
            trailing: IconButton(
              tooltip: l10n.addTask,
              onPressed: () => showTaskEditor(context, initial: TaskDraft()),
              icon: const Icon(Icons.add_rounded),
            ),
          ),
        ),
        if (tasks.isEmpty)
          SliverToBoxAdapter(
            child: Text(l10n.plannerSomedayEmpty, style: context.text.bodySmall, textAlign: TextAlign.center),
          )
        else
          SliverList.separated(
            itemCount: tasks.length,
            separatorBuilder: (_, __) => Space.gapSm,
            itemBuilder: (_, i) => TaskTile(
              key: ValueKey(tasks[i].id),
              task: tasks[i],
              list: () => ref.read(inboxProvider.notifier),
            ),
          ),
      ],
    );
  }
}
