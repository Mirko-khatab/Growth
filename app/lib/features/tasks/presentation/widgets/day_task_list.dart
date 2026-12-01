import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/design_system/design_system.dart';
import '../tasks_providers.dart';
import 'task_tile.dart';

/// The tasks of one day as a sliver (used by Today and the Planner).
class DayTaskSliver extends ConsumerWidget {
  const DayTaskSliver({super.key, required this.date, this.emptyText});

  final String date;

  /// shown when nothing is planned; null = show nothing
  final String? emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tasks = ref.watch(dayTasksProvider(date));

    return tasks.when(
      loading: () => const SliverToBoxAdapter(),
      error: (_, __) => const SliverToBoxAdapter(),
      data: (list) {
        if (list.isEmpty) {
          return SliverToBoxAdapter(
            child: emptyText == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Text(emptyText!, style: context.text.bodySmall, textAlign: TextAlign.center),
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
