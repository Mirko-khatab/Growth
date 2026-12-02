import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/storage/preferences.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../habits/domain/habit.dart';
import '../../habits/presentation/habits_providers.dart';
import '../../habits/presentation/widgets/habit_tile.dart';
import '../../journal/journal_screens.dart';
import '../../medications/domain/medication.dart';
import '../../medications/presentation/dose_tile.dart';
import '../../medications/presentation/medication_editor_sheet.dart';
import '../../medications/presentation/medications_providers.dart';
import '../../shell/tab_page.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../tasks/presentation/widgets/day_task_list.dart';
import '../../tasks/presentation/widgets/quick_add_bar.dart';
import '../../tasks/presentation/widgets/task_editor_sheet.dart';

/// Just today, bright and in one list: a colorful progress banner, medicines (pink), tasks (blue),
/// habits as a grid of big tiles (peach), and a line of reflection. Confetti when everything is done.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final today = Dates.today();
    final doses = ref.watch(dosesProvider(today));
    final tasks = ref.watch(dayTasksProvider(today)).valueOrNull ?? const <TaskItem>[];
    final habits = ref.watch(habitsControllerProvider).valueOrNull ?? const <Habit>[];
    final nothing = doses.isEmpty && tasks.isEmpty && habits.isEmpty;

    return TabPage(
      // the greeting is the header here
      title: '',
      onRefresh: () async {
        ref
          ..invalidate(dayTasksProvider(today))
          ..invalidate(habitsControllerProvider);
        await ref.read(habitsControllerProvider.future);
      },
      slivers: [
        const SliverToBoxAdapter(child: _Greeting()),
        const SliverToBoxAdapter(child: Space.gapLg),
        if (nothing)
          const SliverToBoxAdapter(child: _ClearDay())
        else
          SliverToBoxAdapter(child: _ProgressBanner(doses: doses, tasks: tasks, habits: habits)),

        // medicines
        if (doses.isNotEmpty) ...[
          const SliverToBoxAdapter(child: Space.gapXl),
          SliverToBoxAdapter(
            child: _SectionTitle(
              emoji: '💊',
              title: l10n.todayMedicines,
              tone: context.pastels.pink,
              action: IconButton(
                tooltip: l10n.medsTitle,
                onPressed: () => context.push(Routes.medications),
                icon: const Icon(Icons.tune_rounded),
              ),
            ),
          ),
          SliverList.separated(
            itemCount: doses.length,
            separatorBuilder: (_, __) => Space.gapSm,
            itemBuilder: (_, i) => DoseTile(key: ValueKey('${doses[i].medication.id}${doses[i].time}'), dose: doses[i]),
          ),
        ],

        // tasks
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: _SectionTitle(emoji: '✅', title: l10n.todayTasks, tone: context.pastels.sky)),
        SliverToBoxAdapter(child: QuickAddBar(key: ValueKey(today), date: today)),
        const SliverToBoxAdapter(child: Space.gapMd),
        DayTaskSliver(date: today),

        // habits: a 2-column grid of big tiles
        if (habits.isNotEmpty) ...[
          const SliverToBoxAdapter(child: Space.gapXl),
          SliverToBoxAdapter(
            child: _SectionTitle(
              emoji: '🔥',
              title: l10n.todayHabits,
              tone: context.pastels.peach,
              action: IconButton(
                tooltip: l10n.addHabit,
                onPressed: () => context.push(Routes.habitNew),
                icon: const Icon(Icons.add_rounded),
              ),
            ),
          ),
          _HabitGrid(habits: habits),
        ],

        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: JournalCard(date: today)),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final name = ref.watch(authControllerProvider.select((a) => a.valueOrNull?.displayName ?? ''));
    final now = DateTime.now();
    final (emoji, withName, short) = switch (now.hour) {
      < 12 => ('☀️', l10n.greetingMorning(name), l10n.greetingMorningShort),
      < 18 => ('🌤️', l10n.greetingAfternoon(name), l10n.greetingAfternoonShort),
      _ => ('🌙', l10n.greetingEvening(name), l10n.greetingEveningShort),
    };
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fmt.n('${l10n.weekdayName(now.weekday)} · ${l10n.dayMonth(now)}'),
                style: context.text.labelLarge?.copyWith(color: context.colors.onBgMuted),
              ),
              Text(name.isEmpty ? short : withName, style: context.text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        Text(emoji, style: const TextStyle(fontSize: 40))
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .moveY(begin: 0, end: -4, duration: 1600.ms, curve: Curves.easeInOut),
      ],
    ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.1, end: 0);
  }
}

/// A heading with an emoji badge in the section's pastel.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.emoji, required this.title, required this.tone, this.action});

  final String emoji;
  final String title;
  final PastelTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tone.bg, borderRadius: Radii.brMd),
              child: Text(emoji, style: const TextStyle(fontSize: 18)),
            ),
            Space.gapMd,
            Expanded(child: Text(title, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
            if (action != null) action!,
          ],
        ),
      );
}

/// "4 of 7 done today" in a bright gradient banner, with a cheer that changes as you go,
/// and confetti the moment everything is done.
class _ProgressBanner extends ConsumerStatefulWidget {
  const _ProgressBanner({required this.doses, required this.tasks, required this.habits});

  final List<Dose> doses;
  final List<TaskItem> tasks;
  final List<Habit> habits;

  @override
  ConsumerState<_ProgressBanner> createState() => _ProgressBannerState();
}

class _ProgressBannerState extends ConsumerState<_ProgressBanner> {
  bool? _wasAllDone;

  (int done, int total) get _counts {
    final build = widget.habits.where((h) => !h.isQuit && h.stats.todayStatus != 'not_scheduled');
    final total = widget.doses.length + widget.tasks.length + build.length;
    final done = widget.doses.where((d) => d.status != DoseStatus.pending).length +
        widget.tasks.where((t) => t.done).length +
        build.where((h) => h.stats.isHandledToday).length;
    return (done, total);
  }

  /// Celebrate once per day, and only when it happens while you're here (not on opening the app).
  void _maybeCelebrate(bool allDone) {
    final before = _wasAllDone;
    _wasAllDone = allDone;
    if (before != false || !allDone) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final today = Dates.today();
    if (prefs.getString('today.celebrated') == today) return;
    prefs.setString('today.celebrated', today);
    HapticFeedback.heavyImpact();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showCelebration(
        context,
        title: context.l10n.todayCelebrateTitle,
        body: context.l10n.todayCelebrateBody,
        color: context.colors.primary,
        hero: const Text('🎉', style: TextStyle(fontSize: 88)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final fmt = ref.fmt(context);
    final (done, total) = _counts;
    if (total == 0) return const SizedBox.shrink();
    final ratio = done / total;
    final all = done == total;
    _maybeCelebrate(all);

    final cheer = all
        ? '🎉 ${l10n.todayAllDone}'
        : ratio == 0
            ? l10n.todayCheerStart
            : ratio >= 0.7
                ? l10n.todayCheerAlmost
                : l10n.todayCheerGoing;

    return Container(
      padding: const EdgeInsets.all(Space.xl),
      decoration: BoxDecoration(
        borderRadius: Radii.brXl,
        gradient: all
            ? const LinearGradient(colors: [Color(0xFF12B76A), Color(0xFF3DD68C)])
            : LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [c.primary, c.primaryLight],
              ),
        boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.2), blurRadius: 18, offset: const Offset(0, 4))],
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 72,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: 1,
                  strokeWidth: 8,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ratio),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) =>
                      CircularProgressIndicator(value: v, strokeWidth: 8, strokeCap: StrokeCap.round, color: Colors.white),
                ),
                Center(
                  child: Text(
                    fmt.n('${(100 * ratio).round()}%'),
                    style: context.text.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Space.gapLg,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fmt.n(l10n.todayProgress(done, total)),
                  style: context.text.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                Space.gapXs,
                Text(cheer, style: context.text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.92))),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 350.ms).scaleXY(begin: 0.97, end: 1, curve: Curves.easeOutBack);
  }
}

/// Nothing at all today: three big, colorful ways to start.
class _ClearDay extends StatelessWidget {
  const _ClearDay();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.pastels;
    Widget choice(String emoji, String label, PastelTone tone, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: GlassCard(
            color: tone.bg,
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
            child: Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 24)),
                Space.gapMd,
                Expanded(child: Text(label, style: context.text.titleMedium?.copyWith(color: tone.fg))),
                Icon(Icons.add_circle_rounded, color: tone.fg),
              ],
            ),
          ),
        );
    return GlassCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('🌱', style: TextStyle(fontSize: 48), textAlign: TextAlign.center)
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scaleXY(begin: 1, end: 1.08, duration: 1400.ms, curve: Curves.easeInOut),
          Space.gapSm,
          Text(l10n.todayClear, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
          Text(l10n.todayClearBody, style: context.text.bodyMedium, textAlign: TextAlign.center),
          Space.gapMd,
          choice('✅', l10n.addTask, p.sky, () => showTaskEditor(context, initial: TaskDraft(dueDate: Dates.today()))),
          choice('💊', l10n.addMedicine, p.pink, () => showMedicationEditor(context)),
          choice('🔥', l10n.addHabit, p.peach, () => context.push(Routes.habitNew)),
        ],
      ),
    );
  }
}

class _HabitGrid extends StatelessWidget {
  const _HabitGrid({required this.habits});

  final List<Habit> habits;

  static int _rank(String status) => switch (status) {
        'pending' => 0,
        'clean' || 'relapse' => 1,
        _ => 2,
      };

  @override
  Widget build(BuildContext context) {
    // what's left to do first
    final sorted = [...habits]..sort((a, b) => _rank(a.stats.todayStatus).compareTo(_rank(b.stats.todayStatus)));
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: Space.md,
        crossAxisSpacing: Space.md,
        mainAxisExtent: 156,
      ),
      itemCount: sorted.length,
      itemBuilder: (_, i) => HabitTile(key: ValueKey(sorted[i].id), habit: sorted[i])
          .animate()
          .fadeIn(delay: (40 * i).ms, duration: 300.ms)
          .slideY(begin: 0.15, end: 0),
    );
  }
}
