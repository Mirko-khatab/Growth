import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../domain/task.dart';
import 'tasks_providers.dart';
import 'widgets/task_editor_sheet.dart';
import 'widgets/task_tile.dart';

/// Tasks without a date — "someday" ideas until you schedule them.
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final inbox = ref.watch(inboxProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.inboxTitle)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.taskNew,
        onPressed: () => showTaskEditor(context, initial: TaskDraft()),
        child: const Icon(Icons.add_rounded),
      ),
      body: AmbientBackground(
        child: inbox.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (tasks) => tasks.isEmpty
              ? EmptyState(icon: Icons.inbox_rounded, title: l10n.inboxTitle, body: l10n.inboxEmpty)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                  itemCount: tasks.length,
                  separatorBuilder: (_, __) => Space.gapMd,
                  itemBuilder: (_, i) => TaskTile(
                    key: ValueKey(tasks[i].id),
                    task: tasks[i],
                    list: () => ref.read(inboxProvider.notifier),
                  ),
                ),
        ),
      ),
    );
  }
}
