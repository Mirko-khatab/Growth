import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/design_system/icon_sets.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/money.dart';
import '../domain/habit.dart';
import 'habits_providers.dart';

/// Create (habitId == null) or edit a habit.
class HabitEditorScreen extends ConsumerStatefulWidget {
  const HabitEditorScreen({super.key, this.habitId, this.initialKind});

  final String? habitId;
  final HabitKind? initialKind;

  @override
  ConsumerState<HabitEditorScreen> createState() => _HabitEditorScreenState();
}

class _HabitEditorScreenState extends ConsumerState<HabitEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final HabitDraft _draft;
  late final TextEditingController _name;
  late final TextEditingController _why;
  late final TextEditingController _cost;
  late final TextEditingController _minutes;
  late Currency _currency;
  bool _saving = false;

  bool get _isEdit => widget.habitId != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.habitId == null ? null : ref.read(habitProvider(widget.habitId!));
    _draft = existing != null ? HabitDraft.from(existing) : HabitDraft(kind: widget.initialKind ?? HabitKind.build);
    _name = TextEditingController(text: _draft.name);
    _why = TextEditingController(text: _draft.why ?? '');
    _cost = TextEditingController(text: _draft.costPerDay?.decimal ?? '');
    _minutes = TextEditingController(text: _draft.minutesPerDay?.toString() ?? '');
    _currency = _draft.costPerDay?.currency ?? Currency.iqd;
  }

  @override
  void dispose() {
    _name.dispose();
    _why.dispose();
    _cost.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    _draft
      ..name = _name.text
      ..why = _why.text
      ..costPerDay = _cost.text.trim().isEmpty ? null : Money.tryParse(_cost.text, _currency)
      ..minutesPerDay = int.tryParse(_minutes.text.trim());

    final controller = ref.read(habitsControllerProvider.notifier);
    try {
      if (_draft.reminderTimes.isNotEmpty) await ref.read(notificationServiceProvider).requestPermission();
      if (_isEdit) {
        await controller.save(widget.habitId!, _draft);
        if (mounted) context.pop();
      } else {
        final habit = await controller.create(_draft);
        if (mounted) context.pushReplacement(Routes.habitDetail(habit.id));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l10n.habitDeleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.commonDelete, style: TextStyle(color: context.colors.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(habitsControllerProvider.notifier).delete(widget.habitId!);
      if (mounted) context.go(Routes.habits);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  Future<void> _archive() async {
    try {
      await ref.read(habitsControllerProvider.notifier).archive(widget.habitId!);
      if (mounted) context.go(Routes.habits);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(context.l10n, e))));
    }
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _draft.startedAt.isAfter(now) ? now : _draft.startedAt,
      firstDate: DateTime(now.year - 10),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    var picked = DateTime(date.year, date.month, date.day, _draft.startedAt.hour, _draft.startedAt.minute);
    if (_draft.kind == HabitKind.quit) {
      final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_draft.startedAt));
      if (time != null) picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    }
    setState(() => _draft.startedAt = picked.isAfter(now) ? now : picked);
  }

  Future<void> _addReminder() async {
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 21, minute: 0));
    if (time == null) return;
    final value = Dates.hhmm(time.hour, time.minute);
    if (!_draft.reminderTimes.contains(value)) {
      setState(() => _draft.reminderTimes = [..._draft.reminderTimes, value]..sort());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final isQuit = _draft.kind == HabitKind.quit;
    final color = HabitColors.parse(_draft.color);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? l10n.habitEdit : l10n.habitNew),
        actions: [
          if (_isEdit) ...[
            IconButton(tooltip: l10n.commonArchive, onPressed: _archive, icon: const Icon(Icons.archive_outlined)),
            IconButton(
                tooltip: l10n.commonDelete, onPressed: _delete, icon: Icon(Icons.delete_outline, color: c.danger)),
          ],
        ],
      ),
      body: AmbientBackground(
        animate: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                Space.page, Space.md, Space.page, Space.xxxl + MediaQuery.paddingOf(context).bottom),
            children: [
              if (!_isEdit) ...[
                Row(
                  children: [
                    Expanded(
                      child: _KindCard(
                        title: l10n.habitKindBuild,
                        hint: l10n.habitKindBuildHint,
                        icon: Icons.trending_up_rounded,
                        selected: !isQuit,
                        onTap: () => setState(() => _draft.kind = HabitKind.build),
                      ),
                    ),
                    Space.gapMd,
                    Expanded(
                      child: _KindCard(
                        title: l10n.habitKindQuit,
                        hint: l10n.habitKindQuitHint,
                        icon: Icons.block_rounded,
                        selected: isQuit,
                        onTap: () => setState(() => _draft.kind = HabitKind.quit),
                      ),
                    ),
                  ],
                ),
                Space.gapXl,
              ],
              TextFormField(
                controller: _name,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.habitName,
                  hintText: isQuit ? l10n.habitNameHintQuit : l10n.habitNameHintBuild,
                  counterText: '',
                  prefixIcon: Icon(HabitIcons.of(_draft.icon), color: color),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
              ),
              Space.gapXl,
              _Section(l10n.habitIcon),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final entry in HabitIcons.all.entries)
                    _IconChoice(
                      icon: entry.value,
                      selected: _draft.icon == entry.key,
                      color: color,
                      onTap: () => setState(() => _draft.icon = entry.key),
                    ),
                ],
              ),
              Space.gapXl,
              _Section(l10n.habitColor),
              Wrap(
                spacing: Space.md,
                runSpacing: Space.md,
                children: [
                  for (final swatch in HabitColors.all)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _draft.color = HabitColors.toHex(swatch));
                      },
                      child: AnimatedContainer(
                        duration: Motion.fast,
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(color: swatch == color ? c.onBg : Colors.transparent, width: 3),
                          boxShadow: swatch == color
                              ? [BoxShadow(color: swatch.withValues(alpha: 0.5), blurRadius: 12)]
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              Space.gapXl,
              if (!isQuit) ...[
                _Section(l10n.habitSchedule),
                _ScheduleEditor(
                  schedule: _draft.schedule,
                  onChanged: (s) => setState(() => _draft.schedule = s),
                ),
                Space.gapXl,
              ],
              _Section(isQuit ? l10n.habitQuitSince : l10n.habitStartDate),
              ActionChip(
                avatar: const Icon(Icons.event_rounded, size: 18),
                label: Text(fmt.n(isQuit
                    ? '${l10n.dayMonth(_draft.startedAt)} ${_draft.startedAt.year} · ${Dates.hhmm(_draft.startedAt.hour, _draft.startedAt.minute)}'
                    : '${l10n.dayMonth(_draft.startedAt)} ${_draft.startedAt.year}')),
                onPressed: _pickStart,
              ),
              Space.gapXl,
              if (isQuit) ...[
                _Section(l10n.habitValueSection),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _cost,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(labelText: l10n.habitCostPerDay),
                        validator: (v) => v == null || v.trim().isEmpty || Money.tryParse(v, _currency) != null
                            ? null
                            : l10n.validationNumber,
                      ),
                    ),
                    Space.gapSm,
                    SegmentedButton<Currency>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: Currency.iqd, label: Text('IQD')),
                        ButtonSegment(value: Currency.usd, label: Text('USD')),
                      ],
                      selected: {_currency},
                      onSelectionChanged: (s) => setState(() => _currency = s.first),
                    ),
                  ],
                ),
                Space.gapMd,
                TextFormField(
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(labelText: l10n.habitMinutesPerDay),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final n = int.tryParse(v);
                    return n == null || n > 1440 ? l10n.validationNumber : null;
                  },
                ),
                Space.gapXl,
              ],
              TextFormField(
                controller: _why,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                decoration: InputDecoration(labelText: l10n.habitWhy, hintText: l10n.habitWhyHint),
              ),
              Space.gapLg,
              _Section(l10n.habitReminders),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final t in _draft.reminderTimes)
                    InputChip(
                      avatar: const Icon(Icons.notifications_active_outlined, size: 18),
                      label: Text(fmt.n(t)),
                      onDeleted: () => setState(() => _draft.reminderTimes = [..._draft.reminderTimes]..remove(t)),
                    ),
                  if (_draft.reminderTimes.length < 5)
                    ActionChip(
                      avatar: const Icon(Icons.add_alarm_rounded, size: 18),
                      label: Text(l10n.habitAddReminder),
                      onPressed: _addReminder,
                    ),
                ],
              ),
              Space.gapXxl,
              GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Text(text, style: context.text.titleSmall?.copyWith(color: context.colors.onBgMuted)),
      );
}

class _KindCard extends StatelessWidget {
  const _KindCard(
      {required this.title, required this.hint, required this.icon, required this.selected, required this.onTap});

  final String title;
  final String hint;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedScale(
      duration: Motion.fast,
      scale: selected ? 1 : 0.97,
      child: GlassCard(
        tinted: selected,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: selected ? c.primary : c.onBgMuted),
            Space.gapSm,
            Text(title, style: context.text.titleSmall),
            Text(hint, style: context.text.bodySmall, maxLines: 2),
          ],
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({required this.icon, required this.selected, required this.color, required this.onTap});

  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: Radii.brMd,
      child: AnimatedContainer(
        duration: Motion.fast,
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.2) : c.glass,
          borderRadius: Radii.brMd,
          border: Border.all(color: selected ? color : c.glassBorder, width: selected ? 2 : 1),
        ),
        child: Icon(icon, color: selected ? color : c.onBgMuted),
      ),
    );
  }
}

class _ScheduleEditor extends ConsumerWidget {
  const _ScheduleEditor({required this.schedule, required this.onChanged});

  final Schedule schedule;
  final ValueChanged<Schedule> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final firstWeekday = firstWeekdayFor(Localizations.localeOf(context).languageCode);
    final order = [for (var i = 0; i < 7; i++) (firstWeekday - 1 + i) % 7 + 1];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<ScheduleType>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: ScheduleType.daily, label: Text(l10n.scheduleDaily)),
            ButtonSegment(value: ScheduleType.weekdays, label: Text(l10n.scheduleWeekdays)),
            ButtonSegment(value: ScheduleType.weekly, label: Text(l10n.scheduleWeekly)),
          ],
          selected: {schedule.type},
          onSelectionChanged: (s) => onChanged(switch (s.first) {
            ScheduleType.daily => const Schedule.daily(),
            ScheduleType.weekdays => const Schedule.weekdays([1, 2, 3, 4, 5]),
            ScheduleType.weekly => const Schedule.weekly(3),
          }),
        ),
        Space.gapMd,
        if (schedule.type == ScheduleType.weekdays)
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              for (final wd in order)
                FilterChip(
                  label: Text(l10n.weekdayName(wd)),
                  selected: schedule.days.contains(wd),
                  onSelected: (sel) {
                    final days = {...schedule.days};
                    sel ? days.add(wd) : days.remove(wd);
                    if (days.isNotEmpty) onChanged(Schedule.weekdays(days.toList()..sort()));
                  },
                ),
            ],
          ),
        if (schedule.type == ScheduleType.weekly)
          Row(
            children: [
              IconButton.filledTonal(
                onPressed:
                    schedule.timesPerWeek! > 1 ? () => onChanged(Schedule.weekly(schedule.timesPerWeek! - 1)) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Text(
                  fmt.n(l10n.timesPerWeek(schedule.timesPerWeek!)),
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium,
                ),
              ),
              IconButton.filledTonal(
                onPressed:
                    schedule.timesPerWeek! < 7 ? () => onChanged(Schedule.weekly(schedule.timesPerWeek! + 1)) : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
      ],
    );
  }
}
