import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../domain/task.dart';
import '../tasks_providers.dart';
import 'task_editor_sheet.dart';

/// Type and hit enter: the fastest way to log a task for the selected day.
/// The tune icon opens the full editor with what you've typed so far.
class QuickAddBar extends ConsumerStatefulWidget {
  const QuickAddBar({super.key, required this.date});

  /// "YYYY-MM-DD"
  final String date;

  @override
  ConsumerState<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends ConsumerState<QuickAddBar> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _controller.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(taskActionsProvider).create(TaskDraft(title: title, dueDate: widget.date));
      HapticFeedback.lightImpact();
      _controller.clear();
      _focus.requestFocus(); // keep typing the next one
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlassCard(
      padding: const EdgeInsetsDirectional.only(start: Space.lg, end: Space.xs),
      child: Row(
        children: [
          Icon(Icons.add_task_rounded, color: c.primary),
          Space.gapMd,
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: context.l10n.taskAddHint,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.taskNew,
            onPressed: () => showTaskEditor(
              context,
              initial: TaskDraft(title: _controller.text.trim(), dueDate: widget.date),
            ).then((_) => _controller.clear()),
            icon: Icon(Icons.tune_rounded, color: c.onBgMuted),
          ),
          AnimatedSwitcher(
            duration: Motion.fast,
            child: _busy
                ? const Padding(
                    padding: EdgeInsets.all(Space.md),
                    child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(onPressed: _submit, icon: Icon(Icons.arrow_upward_rounded, color: c.primary)),
          ),
        ],
      ),
    );
  }
}
