import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/design_system/icon_sets.dart';
import '../../../../core/entitlements/entitlement_gate.dart';
import '../../../../core/entitlements/entitlements.dart';
import '../../../../core/l10n/error_messages.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/formatters.dart';
import '../../../goals/domain/goal.dart';
import '../../../goals/presentation/goals_providers.dart';
import '../../domain/task.dart';
import '../task_labels.dart';
import '../tasks_providers.dart';

/// Create (task == null) or edit a task in a bottom sheet.
Future<void> showTaskEditor(BuildContext context, {TaskItem? task, TaskDraft? initial}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TaskEditor(task: task, initial: initial),
  );
}

class _TaskEditor extends ConsumerStatefulWidget {
  const _TaskEditor({this.task, this.initial});

  final TaskItem? task;
  final TaskDraft? initial;

  @override
  ConsumerState<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<_TaskEditor> {
  final _form = GlobalKey<FormState>();
  late final TaskDraft _draft =
      widget.task != null ? TaskDraft.from(widget.task!) : (widget.initial ?? TaskDraft(dueDate: Dates.today()));
  late final _title = TextEditingController(text: _draft.title);
  late final _notes = TextEditingController(text: _draft.notes ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<String?> _pickDate(String? current, {DateTime? first}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null ? Dates.parseYmd(current) : now,
      firstDate: first ?? DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    return picked == null ? null : Dates.ymd(picked);
  }

  Future<void> _pickTime() async {
    final parts = _draft.dueTime?.split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: parts == null ? TimeOfDay.now() : TimeOfDay(hour: parts[0], minute: parts[1]),
    );
    if (picked != null) setState(() => _draft.dueTime = Dates.hhmm(picked.hour, picked.minute));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    _draft
      ..title = _title.text
      ..notes = _notes.text;
    if (_draft.recurrence.isRecurring) _draft.dueDate ??= Dates.today();
    final actions = ref.read(taskActionsProvider);
    try {
      widget.task == null ? await actions.create(_draft) : await actions.update(widget.task!, _draft);
      if (mounted) Navigator.pop(context);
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
    final canRepeat = (ref.watch(entitlementsProvider).valueOrNull ?? Entitlements.guest).can(Feature.tasksRecurring);
    final goals = ref.watch(goalsProvider(GoalStatus.active)).valueOrNull ?? const <Goal>[];
    final firstWeekday = firstWeekdayFor(Localizations.localeOf(context).languageCode);

    String dateLabel(String? ymd, String empty) => ymd == null ? empty : fmt.n(l10n.dayMonth(Dates.parseYmd(ymd)));

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: ColoredBox(
            color: c.bg.withValues(alpha: 0.94),
            child: Form(
              key: _form,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, Space.xl),
                children: [
                  Text(widget.task == null ? l10n.taskNew : l10n.taskEdit, style: context.text.headlineSmall),
                  Space.gapLg,
                  TextFormField(
                    controller: _title,
                    autofocus: widget.task == null,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l10n.taskTitle, counterText: ''),
                    validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
                  ),
                  Space.gapMd,
                  TextFormField(
                    controller: _notes,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(labelText: '${l10n.taskNotes} (${l10n.commonOptional})'),
                  ),
                  Space.gapLg,

                  // when
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      InputChip(
                        avatar: const Icon(Icons.event_rounded, size: 18),
                        label: Text(dateLabel(_draft.dueDate, l10n.taskNoDate)),
                        onPressed: () async {
                          final d = await _pickDate(_draft.dueDate);
                          if (d != null) setState(() => _draft.dueDate = d);
                        },
                        onDeleted: _draft.dueDate == null || _draft.recurrence.isRecurring
                            ? null
                            : () => setState(() => _draft.dueDate = null),
                      ),
                      InputChip(
                        avatar: const Icon(Icons.schedule_rounded, size: 18),
                        label: Text(_draft.dueTime == null ? l10n.taskNoTime : fmt.n(_draft.dueTime!)),
                        onPressed: _pickTime,
                        onDeleted: _draft.dueTime == null ? null : () => setState(() => _draft.dueTime = null),
                      ),
                    ],
                  ),
                  Space.gapLg,

                  // repeat
                  Row(
                    children: [
                      Text(l10n.taskRepeat, style: context.text.titleSmall),
                      if (!canRepeat) ...[Space.gapSm, const ProBadge()],
                    ],
                  ),
                  Space.gapSm,
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final type in RecurrenceType.values)
                        ChoiceChip(
                          label: Text(l10n.repeat(type)),
                          selected: _draft.recurrence.type == type,
                          onSelected: type != RecurrenceType.none && !canRepeat
                              ? null
                              : (_) => setState(() {
                                    _draft.recurrence = type == RecurrenceType.weekdays
                                        ? const Recurrence(RecurrenceType.weekdays, [6, 7])
                                        : Recurrence(type);
                                    if (type != RecurrenceType.none) _draft.dueDate ??= Dates.today();
                                  }),
                        ),
                    ],
                  ),
                  if (_draft.recurrence.type == RecurrenceType.weekdays) ...[
                    Space.gapSm,
                    Wrap(
                      spacing: Space.xs,
                      children: [
                        for (var i = 0; i < 7; i++)
                          Builder(builder: (context) {
                            final wd = (firstWeekday - 1 + i) % 7 + 1;
                            final days = _draft.recurrence.days;
                            return FilterChip(
                              label: Text(l10n.weekdayName(wd)),
                              selected: days.contains(wd),
                              onSelected: (sel) {
                                final next = {...days};
                                sel ? next.add(wd) : next.remove(wd);
                                if (next.isEmpty) return;
                                setState(() =>
                                    _draft.recurrence = Recurrence(RecurrenceType.weekdays, next.toList()..sort()));
                              },
                            );
                          }),
                      ],
                    ),
                  ],
                  if (_draft.recurrence.isRecurring) ...[
                    Space.gapSm,
                    InputChip(
                      avatar: const Icon(Icons.event_busy_rounded, size: 18),
                      label: Text('${l10n.taskEndDate}: ${dateLabel(_draft.endDate, l10n.taskNoEnd)}'),
                      onPressed: () async {
                        final start = _draft.dueDate == null ? null : Dates.parseYmd(_draft.dueDate!);
                        final d = await _pickDate(_draft.endDate ?? _draft.dueDate, first: start);
                        if (d != null) setState(() => _draft.endDate = d);
                      },
                      onDeleted: _draft.endDate == null ? null : () => setState(() => _draft.endDate = null),
                    ),
                  ],
                  Space.gapLg,

                  // category & priority
                  Text(l10n.taskCategory, style: context.text.titleSmall),
                  Space.gapSm,
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final cat in TaskCategory.values)
                        ChoiceChip(
                          avatar: Icon(CategoryStyle.icon(cat.name), size: 18, color: CategoryStyle.color(cat.name)),
                          label: Text(l10n.category(cat)),
                          selected: _draft.category == cat,
                          onSelected: (_) => setState(() => _draft.category = cat),
                        ),
                    ],
                  ),
                  Space.gapLg,
                  Text(l10n.taskPriority, style: context.text.titleSmall),
                  Space.gapSm,
                  SegmentedButton<TaskPriority>(
                    showSelectedIcon: false,
                    segments: [
                      for (final p in TaskPriority.values.reversed)
                        ButtonSegment(value: p, label: Text(l10n.priority(p))),
                    ],
                    selected: {_draft.priority},
                    onSelectionChanged: (s) => setState(() => _draft.priority = s.first),
                  ),

                  // goal link
                  if (goals.isNotEmpty) ...[
                    Space.gapLg,
                    DropdownButtonFormField<String?>(
                      initialValue: goals.any((g) => g.id == _draft.goalId) ? _draft.goalId : null,
                      decoration: InputDecoration(labelText: l10n.taskGoal, prefixIcon: const Icon(Icons.flag_rounded)),
                      items: [
                        DropdownMenuItem(value: null, child: Text(l10n.taskNoGoal)),
                        for (final g in goals)
                          DropdownMenuItem(value: g.id, child: Text(g.title, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (id) => setState(() => _draft.goalId = id),
                    ),
                  ],
                  Space.gapXl,
                  GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
