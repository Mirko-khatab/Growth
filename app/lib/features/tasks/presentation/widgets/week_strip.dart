import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/utils/formatters.dart';
import '../tasks_providers.dart';

/// Seven-day strip with a tiny progress ring per day. Tap a day to plan it; swipe to change week.
class WeekStrip extends ConsumerWidget {
  const WeekStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedDateProvider);
    final firstWeekday = firstWeekdayFor(Localizations.localeOf(context).languageCode);
    final weekStart = Dates.weekStart(selected, firstWeekday);
    final summary = ref.watch(weekSummaryProvider(Dates.ymd(weekStart))).valueOrNull ?? const {};
    final today = Dates.dateOnly(DateTime.now());

    void shiftWeek(int weeks) => ref.read(selectedDateProvider.notifier).state = Dates.addDays(selected, 7 * weeks);

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = (d.primaryVelocity ?? 0) * (context.isRtl ? -1 : 1);
        if (v.abs() > 250) shiftWeek(v > 0 ? -1 : 1);
      },
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Builder(builder: (context) {
                final day = Dates.addDays(weekStart, i);
                return _DayChip(
                  day: day,
                  isSelected: day == selected,
                  isToday: day == today,
                  ratio: summary[Dates.ymd(day)]?.ratio,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(selectedDateProvider.notifier).state = day;
                  },
                );
              }),
            ),
        ],
      ),
    );
  }
}

class _DayChip extends ConsumerWidget {
  const _DayChip({
    required this.day,
    required this.isSelected,
    required this.isToday,
    required this.ratio,
    required this.onTap,
  });

  final DateTime day;
  final bool isSelected;
  final bool isToday;

  /// done / due, null when nothing was due
  final double? ratio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final fmt = ref.fmt(context);
    final name = context.l10n.weekdayName(day.weekday);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        decoration: BoxDecoration(
          color: isSelected ? c.tealGlass : Colors.transparent,
          borderRadius: Radii.brMd,
          border: Border.all(color: isSelected ? c.primary : Colors.transparent),
        ),
        child: Column(
          children: [
            Text(
              name.characters.take(3).toString(),
              style: context.text.labelSmall?.copyWith(color: isToday ? c.primary : c.onBgMuted),
            ),
            Space.gapXs,
            ProgressRing(
              progress: ratio ?? 0,
              size: 34,
              stroke: 3,
              color: ratio == 1 ? c.success : c.primary,
              child: Text(
                fmt.n(day.day),
                style: context.text.labelLarge?.copyWith(
                  fontWeight: isToday || isSelected ? FontWeight.w800 : FontWeight.w500,
                  color: isToday ? c.primary : c.onBg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
