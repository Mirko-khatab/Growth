import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/design_system/icon_sets.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/presentation/task_labels.dart';
import '../domain/goal.dart';
import 'goals_providers.dart';

/// Create (goalId == null) or edit a goal.
class GoalEditorScreen extends ConsumerStatefulWidget {
  const GoalEditorScreen({super.key, this.goalId});

  final String? goalId;

  @override
  ConsumerState<GoalEditorScreen> createState() => _GoalEditorScreenState();
}

class _GoalEditorScreenState extends ConsumerState<GoalEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final GoalDraft _draft;
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _start;
  late final TextEditingController _target;
  late final TextEditingController _unit;
  bool _saving = false;

  bool get _isEdit => widget.goalId != null;

  @override
  void initState() {
    super.initState();
    final existing = _isEdit ? ref.read(goalDetailProvider(widget.goalId!)).valueOrNull?.goal : null;
    _draft = existing != null ? GoalDraft.from(existing) : GoalDraft();
    String num(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());
    _title = TextEditingController(text: _draft.title);
    _description = TextEditingController(text: _draft.description ?? '');
    _start = TextEditingController(text: num(_draft.startValue));
    _target = TextEditingController(text: num(_draft.targetValue));
    _unit = TextEditingController(text: _draft.unit ?? '');
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _start, _target, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _number(String? v, {bool required = false}) {
    if (v == null || v.trim().isEmpty) return required ? context.l10n.validationRequired : null;
    return double.tryParse(v.trim()) == null ? context.l10n.validationNumber : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    _draft
      ..title = _title.text
      ..description = _description.text
      ..startValue = double.tryParse(_start.text.trim())
      ..targetValue = double.tryParse(_target.text.trim())
      ..unit = _unit.text;
    final actions = ref.read(goalActionsProvider);
    try {
      if (_isEdit) {
        await actions.update(widget.goalId!, _draft.toJson(includeType: false));
        if (mounted) context.pop();
      } else {
        final goal = await actions.create(_draft);
        if (mounted) context.pushReplacement(Routes.goalDetail(goal.id));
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
        content: Text(l10n.goalDeleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.commonCancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.commonDelete, style: TextStyle(color: context.colors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(goalActionsProvider).delete(widget.goalId!);
      if (mounted) context.go(Routes.goals);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final numeric = _draft.type != GoalType.milestones;

    final types = [
      (GoalType.increment, l10n.goalTypeIncrement, l10n.goalTypeIncrementHint, Icons.trending_up_rounded),
      (GoalType.absolute, l10n.goalTypeAbsolute, l10n.goalTypeAbsoluteHint, Icons.straighten_rounded),
      (GoalType.milestones, l10n.goalTypeMilestones, l10n.goalTypeMilestonesHint, Icons.checklist_rounded),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? l10n.goalEdit : l10n.goalNew),
        actions: [
          if (_isEdit)
            IconButton(
                tooltip: l10n.commonDelete, onPressed: _delete, icon: Icon(Icons.delete_outline, color: c.danger)),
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
              TextFormField(
                controller: _title,
                maxLength: 160,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l10n.goalTitle, hintText: l10n.goalTitleHint, counterText: ''),
                validator: (v) => (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
              ),
              Space.gapMd,
              TextFormField(
                controller: _description,
                minLines: 1,
                maxLines: 3,
                maxLength: 1000,
                decoration:
                    InputDecoration(labelText: '${l10n.goalDescription} (${l10n.commonOptional})', counterText: ''),
              ),
              Space.gapXl,

              // type is fixed after creation: the progress history depends on it
              if (!_isEdit) ...[
                Text(l10n.goalType, style: context.text.titleSmall),
                Space.gapSm,
                for (final (type, title, hint, icon) in types)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: GlassCard(
                      tinted: _draft.type == type,
                      onTap: () => setState(() => _draft.type = type),
                      padding: const EdgeInsets.all(Space.md),
                      child: Row(
                        children: [
                          Icon(icon, color: _draft.type == type ? c.primary : c.onBgMuted),
                          Space.gapMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: context.text.titleSmall),
                                Text(fmt.n(hint), style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          if (_draft.type == type) Icon(Icons.check_circle_rounded, color: c.primary),
                        ],
                      ),
                    ),
                  ),
                Space.gapLg,
              ],

              if (numeric) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _start,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(labelText: l10n.goalStart, hintText: '0'),
                        validator: _number,
                      ),
                    ),
                    Space.gapMd,
                    Expanded(
                      child: TextFormField(
                        controller: _target,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(labelText: l10n.goalTarget),
                        validator: (v) => _number(v, required: true),
                      ),
                    ),
                    Space.gapMd,
                    Expanded(
                      child: TextFormField(
                        controller: _unit,
                        maxLength: 24,
                        decoration:
                            InputDecoration(labelText: l10n.goalUnit, hintText: l10n.goalUnitHint, counterText: ''),
                      ),
                    ),
                  ],
                ),
                Space.gapLg,
              ],

              InputChip(
                avatar: const Icon(Icons.event_rounded, size: 18),
                label: Text(_draft.deadline == null
                    ? l10n.goalNoDeadline
                    : '${l10n.goalDeadline}: ${fmt.n('${l10n.dayMonth(Dates.parseYmd(_draft.deadline!))} ${_draft.deadline!.substring(0, 4)}')}'),
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _draft.deadline == null ? Dates.addDays(now, 30) : Dates.parseYmd(_draft.deadline!),
                    firstDate: now,
                    lastDate: DateTime(now.year + 10),
                  );
                  if (picked != null) setState(() => _draft.deadline = Dates.ymd(picked));
                },
                onDeleted: _draft.deadline == null ? null : () => setState(() => _draft.deadline = null),
              ),
              Space.gapXl,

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
              Space.gapXl,

              Text(l10n.habitIcon, style: context.text.titleSmall),
              Space.gapSm,
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final entry in GoalIcons.all.entries)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: Space.sm),
                        child: ChoiceChip(
                          label: Icon(entry.value, size: 20),
                          selected: _draft.icon == entry.key,
                          onSelected: (_) => setState(() => _draft.icon = entry.key),
                        ),
                      ),
                  ],
                ),
              ),
              Space.gapLg,
              Wrap(
                spacing: Space.md,
                children: [
                  for (final swatch in HabitColors.all)
                    GestureDetector(
                      onTap: () => setState(() => _draft.color = HabitColors.toHex(swatch)),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color:
                                HabitColors.toHex(swatch) == _draft.color.toUpperCase() ? c.onBg : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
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
