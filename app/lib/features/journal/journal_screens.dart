import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/design_system/design_system.dart';
import '../../core/design_system/icon_sets.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/formatters.dart';
import 'journal.dart';

/// Today-screen card: mood at a glance, tap to reflect.
class JournalCard extends ConsumerWidget {
  const JournalCard({super.key, required this.date});

  /// "YYYY-MM-DD"
  final String date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final entry = ref.watch(journalEntryProvider(date)).valueOrNull;
    final hasEntry = entry != null && !entry.isEmpty;

    return GlassCard(
      tinted: hasEntry,
      onTap: () => context.push(Routes.journalDay(date)),
      child: Row(
        children: [
          Text(entry?.mood == null ? '📝' : moodEmojis[entry!.mood! - 1], style: const TextStyle(fontSize: 30)),
          Space.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.journalToday, style: context.text.titleMedium),
                Text(
                  hasEntry ? (entry.wins ?? entry.note ?? l10n.journalSaved) : l10n.journalPrompt,
                  style: context.text.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Icon(hasEntry ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              color: hasEntry ? c.success : c.onBgMuted),
        ],
      ),
    );
  }
}

/// Reflection for one day. Autosaves while typing.
class JournalEditorScreen extends ConsumerStatefulWidget {
  const JournalEditorScreen({super.key, required this.date});

  final String date;

  @override
  ConsumerState<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  static const _debounce = Duration(milliseconds: 800);

  final _wins = TextEditingController();
  final _improve = TextEditingController();
  final _note = TextEditingController();
  int? _mood;
  Timer? _timer;
  bool _loaded = false;
  bool _dirty = false;
  bool _saved = false;
  late final JournalRepository _repo = ref.read(journalRepositoryProvider);

  /// captured up front: the final save runs from dispose(), where context lookups are unsafe
  late final ProviderContainer _container;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    _repo.get(widget.date).then((entry) {
      if (!mounted) return;
      setState(() {
        _mood = entry?.mood;
        _wins.text = entry?.wins ?? '';
        _improve.text = entry?.improve ?? '';
        _note.text = entry?.note ?? '';
        _loaded = true;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_dirty) _save(); // flush on leave; fire-and-forget is fine for an upsert
    _wins.dispose();
    _improve.dispose();
    _note.dispose();
    super.dispose();
  }

  JournalEntry get _entry => JournalEntry(
        date: widget.date,
        mood: _mood,
        wins: _wins.text.trim(),
        improve: _improve.text.trim(),
        note: _note.text.trim(),
      );

  void _changed() {
    _dirty = true;
    if (_saved) setState(() => _saved = false);
    _timer?.cancel();
    _timer = Timer(_debounce, _save);
  }

  Future<void> _save() async {
    _dirty = false;
    final entry = _entry;
    try {
      await _repo.save(entry);
      _container
        ..invalidate(journalEntryProvider(widget.date))
        ..invalidate(journalHistoryProvider);
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      _dirty = true; // retried on the next keystroke or when leaving
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final day = Dates.parseYmd(widget.date);

    return Scaffold(
      appBar: AppBar(
        title: Text(fmt.n('${l10n.weekdayName(day.weekday)} · ${l10n.dayMonth(day)}')),
        actions: [
          AnimatedOpacity(
            opacity: _saved ? 1 : 0,
            duration: Motion.medium,
            child: Row(
              children: [
                Icon(Icons.cloud_done_rounded, size: 18, color: c.success),
                Space.gapXs,
                Text(l10n.journalSaved, style: context.text.labelMedium?.copyWith(color: c.success)),
                Space.gapLg,
              ],
            ),
          ),
        ],
      ),
      body: AmbientBackground(
        animate: false,
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(
                    Space.page, Space.md, Space.page, Space.xxxl + MediaQuery.paddingOf(context).bottom),
                children: [
                  Text(l10n.journalMood, style: context.text.titleSmall),
                  Space.gapSm,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var m = 1; m <= 5; m++)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _mood = _mood == m ? null : m);
                            _changed();
                          },
                          child: AnimatedScale(
                            duration: Motion.fast,
                            scale: _mood == m ? 1.3 : 1,
                            child: AnimatedOpacity(
                              duration: Motion.fast,
                              opacity: _mood == null || _mood == m ? 1 : 0.4,
                              child: Text(moodEmojis[m - 1], style: const TextStyle(fontSize: 36)),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Space.gapXl,
                  _Field(
                      controller: _wins,
                      label: l10n.journalWins,
                      hint: l10n.journalWinsHint,
                      icon: Icons.emoji_events_outlined,
                      onChanged: _changed),
                  Space.gapLg,
                  _Field(
                      controller: _improve,
                      label: l10n.journalImprove,
                      hint: l10n.journalImproveHint,
                      icon: Icons.trending_up_rounded,
                      onChanged: _changed),
                  Space.gapLg,
                  _Field(
                      controller: _note,
                      label: l10n.journalNote,
                      hint: l10n.journalPrompt,
                      icon: Icons.notes_rounded,
                      onChanged: _changed,
                      lines: 6),
                ],
              ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.onChanged,
    this.lines = 3,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final VoidCallback onChanged;
  final int lines;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines + 6,
      maxLength: 5000,
      onChanged: (_) => onChanged(),
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        alignLabelWithHint: true,
        prefixIcon: Padding(padding: const EdgeInsets.only(bottom: 48), child: Icon(icon)),
        counterText: '',
      ),
    );
  }
}

/// The last 90 days of reflections.
class JournalHistoryScreen extends ConsumerWidget {
  const JournalHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final history = ref.watch(journalHistoryProvider);
    final today = Dates.today();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.journalTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.journalDay(today)),
        icon: const Icon(Icons.edit_rounded),
        label: Text(l10n.journalToday),
      ),
      body: AmbientBackground(
        child: history.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (entries) => entries.isEmpty
              ? EmptyState(icon: Icons.menu_book_rounded, title: l10n.journalTitle, body: l10n.journalEmpty)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => Space.gapMd,
                  itemBuilder: (context, i) {
                    final e = entries[i];
                    final day = Dates.parseYmd(e.date);
                    return GlassCard(
                      onTap: () => context.push(Routes.journalDay(e.date)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.mood == null ? '📝' : moodEmojis[e.mood! - 1], style: const TextStyle(fontSize: 28)),
                          Space.gapMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(fmt.n('${l10n.weekdayName(day.weekday)} · ${l10n.dayMonth(day)}'),
                                    style: context.text.titleSmall),
                                if (e.wins != null)
                                  Text(e.wins!,
                                      style: context.text.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                                if (e.improve != null)
                                  Text(e.improve!,
                                      style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
