import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/habit.dart';
import '../../domain/relapse.dart';
import '../habits_providers.dart';

/// Month heatmap of a habit's history. Swipe or tap the arrows to change month.
class HabitCalendar extends ConsumerStatefulWidget {
  const HabitCalendar({super.key, required this.habit});

  final Habit habit;

  @override
  ConsumerState<HabitCalendar> createState() => _HabitCalendarState();
}

class _HabitCalendarState extends ConsumerState<HabitCalendar> {
  DateTime _month = Dates.firstOfMonth(DateTime.now());

  void _shift(int months) => setState(() => _month = DateTime(_month.year, _month.month + months));

  bool get _canGoForward => _month.isBefore(Dates.firstOfMonth(DateTime.now()));
  bool get _canGoBack => !_month.isBefore(Dates.firstOfMonth(Dates.parseYmd(widget.habit.startDate)));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final days = ref.watch(habitCalendarProvider((widget.habit.id, _month)));
    final firstWeekday = firstWeekdayFor(Localizations.localeOf(context).languageCode);
    final weekdayOrder = [for (var i = 0; i < 7; i++) (firstWeekday - 1 + i) % 7 + 1];
    // previous/next arrows follow reading direction
    final back = context.isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded;
    final forward = context.isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded;

    return GlassCard(
      child: GestureDetector(
        onHorizontalDragEnd: (d) {
          final velocity = (d.primaryVelocity ?? 0) * (context.isRtl ? -1 : 1);
          if (velocity > 200 && _canGoBack) _shift(-1);
          if (velocity < -200 && _canGoForward) _shift(1);
        },
        child: Column(
          children: [
            Row(
              children: [
                IconButton(onPressed: _canGoBack ? () => _shift(-1) : null, icon: Icon(back)),
                Expanded(
                  child:
                      Text(fmt.n(l10n.monthYear(_month)), style: context.text.titleMedium, textAlign: TextAlign.center),
                ),
                IconButton(onPressed: _canGoForward ? () => _shift(1) : null, icon: Icon(forward)),
              ],
            ),
            Space.gapSm,
            Row(
              children: [
                for (final wd in weekdayOrder)
                  Expanded(
                    child: Text(
                      l10n.weekdayName(wd).characters.take(3).toString(),
                      textAlign: TextAlign.center,
                      style: context.text.labelSmall,
                    ),
                  ),
              ],
            ),
            Space.gapSm,
            AnimatedSwitcher(
              duration: Motion.medium,
              child: days.when(
                data: (list) => _Grid(
                  key: ValueKey(_month),
                  days: list,
                  leadingBlanks: (DateTime(_month.year, _month.month).weekday - firstWeekday + 7) % 7,
                  isQuit: widget.habit.isQuit,
                ),
                loading: () => const SizedBox(height: 240, child: Center(child: CircularProgressIndicator())),
                error: (_, __) => const SizedBox(height: 240),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Grid extends ConsumerWidget {
  const _Grid({super.key, required this.days, required this.leadingBlanks, required this.isQuit});

  final List<CalendarDay> days;
  final int leadingBlanks;
  final bool isQuit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.fmt(context);
    final cells = <Widget>[
      for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
      for (final d in days) _DayCell(day: d, label: fmt.n(Dates.parseYmd(d.date).day)),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: cells,
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.label});

  final CalendarDay day;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color? fill, Color? border, Color text) = switch (day.status) {
      'done' || 'clean' => (c.primary, null, c.onPrimary),
      'relapse' => (c.danger, null, Colors.white),
      'skipped' => (c.primaryMuted.withValues(alpha: 0.35), null, c.onBg),
      'missed' => (c.danger.withValues(alpha: 0.14), c.danger.withValues(alpha: 0.4), c.onBg),
      'pending' => (null, c.primary, c.onBg),
      'open' || 'not_scheduled' => (null, null, c.onBgMuted),
      _ => (null, null, c.onBgMuted.withValues(alpha: 0.4)), // before_start, future
    };

    final cell = AnimatedContainer(
      duration: Motion.medium,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: border == null ? null : Border.all(color: border, width: 1.5),
        boxShadow: fill == c.primary ? [BoxShadow(color: c.primary.withValues(alpha: 0.35), blurRadius: 8)] : null,
      ),
      alignment: Alignment.center,
      child: Text(label, style: context.text.labelMedium?.copyWith(color: text, fontWeight: FontWeight.w600)),
    );
    final count = day.count ?? 0;
    return count > 1 ? Tooltip(message: '×$count', child: cell) : cell;
  }
}
