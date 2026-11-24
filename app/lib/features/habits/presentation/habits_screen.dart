import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/error_messages.dart';
import '../../shell/tab_page.dart';
import '../domain/habit.dart';
import 'habits_providers.dart';
import 'widgets/habit_card.dart';

class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  HabitKind _tab = HabitKind.build;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final habits = ref.watch(habitsControllerProvider);

    return TabPage(
      title: l10n.navHabits,
      actions: [
        IconButton.filledTonal(
          tooltip: l10n.habitNew,
          onPressed: () => context.push(Routes.habitNew),
          icon: const Icon(Icons.add_rounded),
        ),
        const SizedBox(width: Space.sm),
      ],
      onRefresh: () => ref.refresh(habitsControllerProvider.future),
      slivers: [
        SliverToBoxAdapter(
          child: SegmentedButton<HabitKind>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: HabitKind.build,
                label: Text(l10n.habitsBuilding),
                icon: const Icon(Icons.trending_up_rounded),
              ),
              ButtonSegment(
                value: HabitKind.quit,
                label: Text(l10n.habitsQuitting),
                icon: const Icon(Icons.block_rounded),
              ),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapLg),
        ...habits.when<List<Widget>>(
          loading: () => [const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()))],
          error: (e, _) => [
            SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.cloud_off_rounded,
                title: localizedError(l10n, e),
                body: '',
                action: IconButton.filledTonal(
                  onPressed: () => ref.invalidate(habitsControllerProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
            ),
          ],
          data: (all) {
            final list = all.where((h) => h.kind == _tab).toList();
            if (list.isEmpty) {
              return [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: _tab == HabitKind.build ? Icons.local_fire_department_rounded : Icons.block_rounded,
                    title: l10n.habitsEmptyTitle,
                    body: l10n.habitsEmptyBody,
                    action: GradientButton(
                      label: l10n.habitNew,
                      icon: Icons.add_rounded,
                      expand: false,
                      onPressed: () => context.push(Routes.habitNew, extra: _tab),
                    ),
                  ),
                ),
              ];
            }
            return [
              SliverList.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => Space.gapMd,
                itemBuilder: (context, i) => HabitCard(key: ValueKey(list[i].id), habit: list[i])
                    .animate(delay: (50 * i).ms)
                    .fadeIn(duration: 300.ms)
                    .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic),
              ),
            ];
          },
        ),
      ],
    );
  }
}
