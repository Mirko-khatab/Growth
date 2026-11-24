import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/habit.dart';
import '../../domain/relapse.dart';
import '../habits_providers.dart';

/// Kind, judgement-free slip logging: when, why, how it felt. Feeds the "why do I slip" report.
Future<void> showRelapseSheet(BuildContext context, Habit habit) async {
  final logged = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RelapseSheet(habit: habit),
  );
  if (logged == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.relapseLogged)));
  }
}

class _RelapseSheet extends ConsumerStatefulWidget {
  const _RelapseSheet({required this.habit});

  final Habit habit;

  @override
  ConsumerState<_RelapseSheet> createState() => _RelapseSheetState();
}

class _RelapseSheetState extends ConsumerState<_RelapseSheet> {
  final _draft = RelapseDraft();
  final _trigger = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _trigger.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _draft.occurredAt,
      firstDate: widget.habit.startedAt.isBefore(now) ? widget.habit.startedAt : now,
      lastDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_draft.occurredAt));
    if (time == null) return;
    var picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isAfter(now)) picked = now;
    if (picked.isBefore(widget.habit.startedAt)) picked = widget.habit.startedAt;
    setState(() => _draft.occurredAt = picked);
  }

  Future<void> _addReason() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.relapseAddReason),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: InputDecoration(labelText: ctx.l10n.relapseReasonName),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text(ctx.l10n.commonSave)),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    try {
      final reason = await ref.read(relapseReasonsProvider.notifier).add(name.trim());
      setState(() => _draft.reasonId = reason.id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    _draft
      ..trigger = _trigger.text
      ..note = _note.text;
    try {
      await ref.read(habitsControllerProvider.notifier).addRelapse(widget.habit, _draft);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final reasons = ref.watch(relapseReasonsProvider).valueOrNull ?? const <RelapseReason>[];
    final when = _draft.occurredAt;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            color: c.bg.withValues(alpha: 0.92),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: c.glassBorder, borderRadius: Radii.brPill),
                    ),
                  ),
                  Space.gapLg,
                  Text(l10n.relapseTitle, style: context.text.headlineSmall),
                  Space.gapXl,
                  _Label(l10n.relapseWhen),
                  ActionChip(
                    avatar: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(fmt.n('${l10n.dayMonth(when)} · ${Dates.hhmm(when.hour, when.minute)}')),
                    onPressed: _pickWhen,
                  ),
                  Space.gapLg,
                  _Label(l10n.relapseReason),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final r in reasons)
                        ChoiceChip(
                          avatar: Icon(ReasonIcons.of(r.icon), size: 18),
                          label: Text(r.label),
                          selected: _draft.reasonId == r.id,
                          onSelected: (sel) {
                            HapticFeedback.selectionClick();
                            setState(() => _draft.reasonId = sel ? r.id : null);
                          },
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 18),
                        label: Text(l10n.relapseAddReason),
                        onPressed: _addReason,
                      ),
                    ],
                  ),
                  Space.gapLg,
                  _Label(l10n.relapseMood),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var m = 1; m <= 5; m++)
                        GestureDetector(
                          onTap: () => setState(() => _draft.mood = _draft.mood == m ? null : m),
                          child: AnimatedContainer(
                            duration: Motion.fast,
                            padding: const EdgeInsets.all(Space.sm),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _draft.mood == m ? c.tealGlass : Colors.transparent,
                              border: Border.all(color: _draft.mood == m ? c.primary : Colors.transparent),
                            ),
                            child: AnimatedScale(
                              duration: Motion.fast,
                              scale: _draft.mood == m ? 1.2 : 1,
                              child: Text(moodEmojis[m - 1], style: const TextStyle(fontSize: 30)),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Space.gapLg,
                  TextField(
                    controller: _trigger,
                    maxLength: 255,
                    decoration: InputDecoration(
                      labelText: '${l10n.relapseTrigger} (${l10n.commonOptional})',
                      hintText: l10n.relapseTriggerHint,
                      counterText: '',
                    ),
                  ),
                  Space.gapMd,
                  TextField(
                    controller: _note,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(labelText: '${l10n.relapseNote} (${l10n.commonOptional})'),
                  ),
                  Space.gapXl,
                  GradientButton(
                      label: l10n.relapseSave, icon: Icons.restart_alt_rounded, loading: _saving, onPressed: _save),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Text(text, style: context.text.titleSmall?.copyWith(color: context.colors.onBgMuted)),
      );
}
