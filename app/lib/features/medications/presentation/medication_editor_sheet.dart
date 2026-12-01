import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../data/medications_repository.dart';
import '../domain/medication.dart';

/// Create (medication == null) or edit a medicine.
Future<void> showMedicationEditor(BuildContext context, {Medication? medication}) =>
    showFrostedSheet<void>(context, _MedicationEditor(medication: medication));

class _MedicationEditor extends ConsumerStatefulWidget {
  const _MedicationEditor({this.medication});

  final Medication? medication;

  @override
  ConsumerState<_MedicationEditor> createState() => _MedicationEditorState();
}

class _MedicationEditorState extends ConsumerState<_MedicationEditor> {
  final _form = GlobalKey<FormState>();
  late final MedicationDraft _draft =
      widget.medication == null ? MedicationDraft() : MedicationDraft.from(widget.medication!);
  late final _name = TextEditingController(text: _draft.name);
  late final _dose = TextEditingController(text: _draft.dose ?? '');
  late final _notes = TextEditingController(text: _draft.notes ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _addTime() async {
    final picked = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 8, minute: 0));
    if (picked == null) return;
    final t = Dates.hhmm(picked.hour, picked.minute);
    setState(() => _draft.times = ({..._draft.times, t}.toList()..sort()));
  }

  Future<String?> _pickDate(String? current, {String? first}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null ? Dates.parseYmd(current) : now,
      firstDate: first != null ? Dates.parseYmd(first) : DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    return picked == null ? null : Dates.ymd(picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_draft.times.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.medTimesRequired)));
      return;
    }
    setState(() => _saving = true);
    _draft
      ..name = _name.text
      ..dose = _dose.text
      ..notes = _notes.text;
    final repo = ref.read(medicationsRepositoryProvider);
    widget.medication == null ? await repo.create(_draft) : await repo.update(widget.medication!.id, _draft);
    // reminders are the point of this screen: ask for permission (and on-time alarms) right here
    final notifications = ref.read(notificationServiceProvider);
    unawaited(notifications.requestPermission().then((_) => notifications.requestExactAlarms()));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.medDeleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.commonDelete)),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(medicationsRepositoryProvider).delete(widget.medication!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final fmt = ref.fmt(context);
    final firstWeekday = firstWeekdayFor(Localizations.localeOf(context).languageCode);
    final med = widget.medication;
    String dateLabel(String ymd) => fmt.n(l10n.dayMonth(Dates.parseYmd(ymd)));

    return Form(
      key: _form,
      child: FrostedSheet(
        title: med == null ? l10n.medNew : l10n.medEdit,
        actions: [
          if (med != null)
            IconButton(
              tooltip: l10n.commonDelete,
              onPressed: _delete,
              icon: Icon(Icons.delete_outline_rounded, color: c.danger),
            ),
        ],
        children: [
          TextFormField(
            controller: _name,
            autofocus: med == null,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: l10n.medName, prefixIcon: const Icon(Icons.medication_rounded)),
            validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
          ),
          Space.gapMd,
          TextFormField(
            controller: _dose,
            decoration: InputDecoration(labelText: '${l10n.medDose} (${l10n.commonOptional})', hintText: l10n.medDoseHint),
          ),
          Space.gapLg,

          Text(l10n.medTimes, style: context.text.titleSmall),
          Space.gapSm,
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final t in _draft.times)
                InputChip(
                  avatar: const Icon(Icons.alarm_rounded, size: 18),
                  label: Text(fmt.n(t)),
                  onDeleted: () => setState(() => _draft.times = [..._draft.times]..remove(t)),
                ),
              ActionChip(avatar: const Icon(Icons.add_rounded, size: 18), label: Text(l10n.medAddTime), onPressed: _addTime),
            ],
          ),
          Space.gapLg,

          Text(l10n.medDays, style: context.text.titleSmall),
          Space.gapSm,
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(l10n.medEveryDay)),
              ButtonSegment(value: false, label: Text(l10n.medSpecificDays)),
            ],
            selected: {_draft.days.isEmpty},
            onSelectionChanged: (s) => setState(() => _draft.days = s.first ? [] : [1, 3, 5]),
          ),
          if (_draft.days.isNotEmpty) ...[
            Space.gapSm,
            Wrap(
              spacing: Space.xs,
              children: [
                for (var i = 0; i < 7; i++)
                  Builder(builder: (context) {
                    final wd = (firstWeekday - 1 + i) % 7 + 1;
                    return FilterChip(
                      label: Text(l10n.weekdayName(wd)),
                      selected: _draft.days.contains(wd),
                      onSelected: (sel) {
                        final next = {..._draft.days};
                        sel ? next.add(wd) : next.remove(wd);
                        if (next.isEmpty) return;
                        setState(() => _draft.days = next.toList()..sort());
                      },
                    );
                  }),
              ],
            ),
          ],
          Space.gapLg,

          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              InputChip(
                avatar: const Icon(Icons.event_rounded, size: 18),
                label: Text('${l10n.medStart}: ${dateLabel(_draft.startDate)}'),
                onPressed: () async {
                  final d = await _pickDate(_draft.startDate);
                  if (d != null) setState(() => _draft.startDate = d);
                },
              ),
              InputChip(
                avatar: const Icon(Icons.event_busy_rounded, size: 18),
                label: Text('${l10n.medEnd}: ${_draft.endDate == null ? l10n.medNoEnd : dateLabel(_draft.endDate!)}'),
                onPressed: () async {
                  final d = await _pickDate(_draft.endDate ?? _draft.startDate, first: _draft.startDate);
                  if (d != null) setState(() => _draft.endDate = d);
                },
                onDeleted: _draft.endDate == null ? null : () => setState(() => _draft.endDate = null),
              ),
            ],
          ),
          Space.gapMd,
          TextFormField(
            controller: _notes,
            maxLines: 2,
            decoration: InputDecoration(labelText: '${l10n.medNotes} (${l10n.commonOptional})', hintText: l10n.medNotesHint),
          ),
          Space.gapMd,
          Text(l10n.medDisclaimer, style: context.text.bodySmall?.copyWith(color: c.onBgMuted)),
          Space.gapXl,
          GradientButton(label: l10n.commonSave, icon: Icons.check_rounded, loading: _saving, onPressed: _save),
          if (med != null) ...[
            Space.gapSm,
            TextButton(
              onPressed: () async {
                await ref.read(medicationsRepositoryProvider).archive(med.id, archived: !med.archived);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(med.archived ? l10n.medRestart : l10n.medStop),
            ),
          ],
        ],
      ),
    );
  }
}
