import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/task.dart';
import '../tasks_providers.dart';
import 'task_editor_sheet.dart';

/// A task row: tap the circle to complete, tap the row to edit, swipe to delete (with undo).
class TaskTile extends ConsumerWidget {
  const TaskTile({super.key, required this.task, required this.list});

  final TaskItem task;

  /// the list showing this row (a day or the inbox), read lazily
  final TaskListController Function() list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final accent = CategoryStyle.color(task.category.name);

    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: Space.xl),
        decoration: BoxDecoration(color: c.danger.withValues(alpha: 0.25), borderRadius: Radii.brLg),
        child: Icon(Icons.delete_outline_rounded, color: c.danger),
      ),
      onDismissed: (_) => _deleteWithUndo(context, ref),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
        onTap: () => showTaskEditor(context, task: task),
        child: Row(
          children: [
            _CheckCircle(
              done: task.done,
              color: accent,
              onTap: () => _toggle(context, ref),
            ),
            Space.gapMd,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: Motion.medium,
                    style: context.text.titleMedium!.copyWith(
                      color: task.done ? c.onBgMuted : c.onBg,
                      decoration: task.done ? TextDecoration.lineThrough : null,
                      decorationColor: c.onBgMuted,
                    ),
                    child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                  if (_hasMeta) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: Space.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (task.overdue && !task.done) _Meta(Icons.error_outline_rounded, l10n.taskOverdue, c.danger),
                        if (task.dueTime != null) _Meta(Icons.schedule_rounded, fmt.n(task.dueTime!), c.onBgMuted),
                        if (task.recurrence.isRecurring) Icon(Icons.repeat_rounded, size: 14, color: c.onBgMuted),
                        if (task.goalId != null) Icon(Icons.flag_rounded, size: 14, color: c.onBgMuted),
                        if (task.notes != null) Icon(Icons.notes_rounded, size: 14, color: c.onBgMuted),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (task.priority == TaskPriority.high && !task.done)
              Container(
                width: 4,
                height: 28,
                decoration: BoxDecoration(color: c.fireEnd, borderRadius: Radii.brPill),
              ),
          ],
        ),
      ),
    );
  }

  bool get _hasMeta =>
      task.overdue || task.dueTime != null || task.recurrence.isRecurring || task.goalId != null || task.notes != null;

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      final goalCompleted = await list().toggle(task);
      if (goalCompleted && context.mounted) await showGoalCelebration(context, CategoryStyle.color(task.category.name));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  /// The row disappears at once; the API call waits until the undo snackbar closes.
  void _deleteWithUndo(BuildContext context, WidgetRef ref) {
    // the tile is gone after this frame, so keep the container and controller, not `ref`
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = list()..hide(task.id);
    final l10n = context.l10n;
    var undone = false;
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text(l10n.taskDeleted),
            action: SnackBarAction(
              label: l10n.commonUndo,
              onPressed: () {
                undone = true;
                controller.reload();
              },
            ),
          ),
        )
        .closed
        .then((_) {
      if (!undone) container.read(taskActionsProvider).delete(task);
    });
  }
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.done, required this.color, required this.onTap});

  final bool done;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: done,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: AnimatedContainer(
          duration: Motion.medium,
          curve: Curves.easeOutBack,
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? color : Colors.transparent,
            border: Border.all(color: color, width: 2),
          ),
          child: AnimatedScale(
            duration: Motion.medium,
            curve: Curves.easeOutBack,
            scale: done ? 1 : 0,
            child: Icon(Icons.check_rounded, size: 18, color: context.colors.onPrimary),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text, this.color);

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 2),
        Text(text, style: context.text.labelSmall?.copyWith(color: color)),
      ],
    );
  }
}
