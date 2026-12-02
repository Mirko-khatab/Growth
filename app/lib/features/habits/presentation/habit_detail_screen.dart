import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/ads/reward_gate.dart';
import '../../../core/design_system/icon_sets.dart';
import '../../auth/presentation/account_gate.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../../core/l10n/error_messages.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../domain/habit.dart';
import 'habits_providers.dart';
import 'widgets/check_button.dart';
import 'widgets/clean_timer.dart';
import 'widgets/habit_calendar.dart';
import 'widgets/habit_card.dart';
import 'widgets/relapse_report_view.dart';
import 'widgets/relapse_sheet.dart';

class HabitDetailScreen extends ConsumerWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habit = ref.watch(habitProvider(habitId));
    final l10n = context.l10n;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        actions: [
          if (habit != null)
            IconButton(
              tooltip: l10n.habitEdit,
              onPressed: () => context.push(Routes.habitEdit(habit.id)),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: AmbientBackground(
        child: habit == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  Space.page,
                  MediaQuery.paddingOf(context).top + kToolbarHeight,
                  Space.page,
                  Space.xxxl + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  _Hero(habit: habit),
                  Space.gapLg,
                  _StatsRow(habit: habit),
                  if (habit.isQuit) ...[Space.gapMd, _ValueSaved(habit: habit)],
                  if (habit.why != null) ...[
                    Space.gapMd,
                    _Why(text: habit.why!, color: HabitColors.parse(habit.color))
                  ],
                  Space.gapXl,
                  SectionHeader(title: l10n.calendarTitle),
                  HabitCalendar(habit: habit),
                  if (habit.isQuit) ...[
                    Space.gapXl,
                    SectionHeader(title: l10n.reportTitle),
                    // server-side report: needs an account, and a video (or Premium) for free users
                    if (ref.watch(authControllerProvider.select((a) => a.valueOrNull != null)))
                      RewardGate(child: RelapseReportView(habitId: habit.id))
                    else
                      InlineAccountPrompt(message: l10n.accountRequiredReports),
                    Space.gapXl,
                    SectionHeader(title: l10n.relapsesRecent),
                    _RecentRelapses(habit: habit),
                  ],
                ].animate(interval: 40.ms).fadeIn(duration: 300.ms).slideY(begin: 0.04, end: 0),
              ),
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final color = HabitColors.parse(habit.color);
    final s = habit.stats;
    final alive = habit.isQuit ? s.todayStatus == 'clean' : s.isHandledToday;

    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(Space.sm),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: Radii.brMd),
                child: Icon(HabitIcons.of(habit.icon), color: color),
              ),
              Space.gapMd,
              Expanded(child: Text(habit.name, style: context.text.headlineSmall)),
            ],
          ),
          Space.gapXl,
          FireStreak(days: s.currentStreak, size: 64, alive: alive, showCount: false),
          Space.gapSm,
          Text(fmt.streak(s.currentStreak, s.streakUnit), style: context.text.displaySmall),
          if (habit.isQuit && s.cleanSince != null) ...[
            Space.gapXs,
            Text(l10n.cleanFor, style: context.text.bodySmall),
            CleanTimer(
                since: s.cleanSince!, showSeconds: true, style: context.text.titleLarge?.copyWith(color: c.primary)),
          ],
          if (s.nextMilestone != null) ...[
            Space.gapMd,
            _MilestoneBar(
                current: s.currentStreak, next: s.nextMilestone!, label: fmt.n(l10n.nextMilestone(s.nextMilestone!))),
          ],
          Space.gapXl,
          if (habit.isQuit)
            OutlinedButton.icon(
              onPressed: () => showRelapseSheet(context, habit),
              icon: Icon(Icons.healing_rounded, color: c.danger),
              label: Text(l10n.relapseButton, style: TextStyle(color: c.danger)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: c.danger.withValues(alpha: 0.5)),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.md),
              ),
            )
          else
            _BuildActions(habit: habit, color: color),
        ],
      ),
    );
  }
}

class _BuildActions extends ConsumerWidget {
  const _BuildActions({required this.habit, required this.color});

  final Habit habit;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final status = habit.stats.todayStatus;
    if (status == 'not_scheduled') {
      return Chip(avatar: const Icon(Icons.bedtime_outlined, size: 18), label: Text(l10n.checkInNotToday));
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CheckButton(done: status == 'done', color: color, size: 64, onTap: () => toggleCheckIn(context, ref, habit)),
        if (status == 'pending') ...[
          Space.gapLg,
          TextButton.icon(
            onPressed: () async {
              try {
                await ref.read(habitsControllerProvider.notifier).checkIn(habit, status: 'skipped');
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
                }
              }
            },
            icon: const Icon(Icons.redo_rounded),
            label: Text(l10n.checkInSkip),
          ),
        ],
        if (status == 'skipped') ...[
          Space.gapLg,
          Chip(label: Text(l10n.checkInSkipped)),
          IconButton(
            tooltip: l10n.commonUndo,
            onPressed: () => ref.read(habitsControllerProvider.notifier).undoCheckIn(habit),
            icon: const Icon(Icons.undo_rounded),
          ),
        ],
      ],
    );
  }
}

class _MilestoneBar extends StatelessWidget {
  const _MilestoneBar({required this.current, required this.next, required this.label});

  final int current;
  final int next;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: (current / next).clamp(0, 1)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => ClipRRect(
            borderRadius: Radii.brPill,
            child: LinearProgressIndicator(value: v, minHeight: 6, backgroundColor: c.glassBorder, color: c.fireStart),
          ),
        ),
        Space.gapXs,
        Text(label, style: context.text.labelMedium),
      ],
    );
  }
}

class _StatsRow extends ConsumerWidget {
  const _StatsRow({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final s = habit.stats;
    final tiles = [
      (l10n.statBest, fmt.n(s.bestStreak), Icons.emoji_events_rounded),
      (l10n.statSuccess, s.successRate30d == null ? '–' : fmt.percent(s.successRate30d!), Icons.insights_rounded),
      if (habit.isQuit) (l10n.statSlips, fmt.n(s.relapseCount ?? 0), Icons.healing_rounded),
    ];
    return Row(
      children: [
        for (final (i, (label, value, icon)) in tiles.indexed) ...[
          if (i > 0) Space.gapMd,
          Expanded(
            child: GlassCard(
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: context.colors.onBgMuted),
                  Space.gapSm,
                  Text(value, style: context.text.headlineSmall),
                  Text(label, style: context.text.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ValueSaved extends ConsumerWidget {
  const _ValueSaved({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final money = habit.stats.savedMoney;
    final minutes = habit.stats.savedMinutes;
    if (money == null && minutes == null) return const SizedBox.shrink();

    Widget tile(String label, String value, IconData icon, Color color) => Expanded(
          child: GlassCard(
            tinted: true,
            child: Row(
              children: [
                Icon(icon, color: color),
                Space.gapMd,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(value, style: context.text.titleLarge),
                      ),
                      Text(label, style: context.text.labelSmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Row(
      children: [
        if (money != null) tile(l10n.savedMoney, fmt.money(money), Icons.savings_rounded, c.success),
        if (money != null && minutes != null) Space.gapMd,
        if (minutes != null) tile(l10n.savedTime, fmt.hm(minutes), Icons.hourglass_bottom_rounded, c.primary),
      ],
    );
  }
}

class _Why extends StatelessWidget {
  const _Why({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.format_quote_rounded, color: color),
          Space.gapMd,
          Expanded(child: Text(text, style: context.text.bodyLarge?.copyWith(fontStyle: FontStyle.italic))),
        ],
      ),
    );
  }
}

class _RecentRelapses extends ConsumerWidget {
  const _RecentRelapses({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final relapses = ref.watch(habitRelapsesProvider(habit.id));

    return relapses.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) {
          return GlassCard(child: Text(l10n.relapsesNone, style: context.text.bodyMedium));
        }
        return GlassCard(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Column(
            children: [
              for (final r in list.take(10))
                ListTile(
                  leading: Icon(ReasonIcons.of(r.reason?.icon), color: context.colors.onBgMuted),
                  title: Text(r.reason?.label ?? l10n.reasonUnspecified),
                  subtitle: Text(
                    fmt.n('${l10n.dayMonth(r.occurredAt)} · ${Dates.hhmm(r.occurredAt.hour, r.occurredAt.minute)}'
                        '${r.trigger != null ? ' · ${r.trigger}' : ''}'),
                  ),
                  trailing: r.mood == null ? null : Text(moodEmojis[r.mood! - 1], style: const TextStyle(fontSize: 22)),
                ),
            ],
          ),
        );
      },
    );
  }
}
