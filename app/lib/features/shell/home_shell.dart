import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/design_system.dart';
import '../../core/notifications/notification_service.dart';
import '../../app/routes.dart';
import '../../core/modules/modules.dart';
import '../habits/presentation/reminder_sync.dart';

/// Ambient background + floating glass bottom navigation around the main tabs.
/// Always present (guests too), so it also owns app-wide side effects (reminders).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  void initState() {
    super.initState();
    final notifications = ref.read(notificationServiceProvider);
    notifications.onOpen = (route) {
      if (mounted) context.push(route);
    };
    // the app was cold-started by tapping a reminder
    notifications.launchRoute().then((route) {
      if (route != null && mounted) context.push(route);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(reminderSyncProvider);
    final shell = widget.shell;
    final l10n = context.l10n;
    final modules = ref.watch(modulesProvider);
    // (router branch, icons, label) — Money and Gym only when switched on in Me
    final items = [
      (ShellBranches.today, Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, l10n.navToday),
      (ShellBranches.planner, Icons.event_note_outlined, Icons.event_note_rounded, l10n.navPlanner),
      (ShellBranches.habits, Icons.local_fire_department_outlined, Icons.local_fire_department_rounded, l10n.navHabits),
      if (modules.contains(AppModule.finance))
        (ShellBranches.finance, Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, l10n.navFinance),
      if (modules.contains(AppModule.gym))
        (ShellBranches.gym, Icons.fitness_center_outlined, Icons.fitness_center_rounded, l10n.navGym),
      (ShellBranches.me, Icons.person_outline_rounded, Icons.person_rounded, l10n.navMe),
    ];
    // a hidden tab that's still open (just switched off) shows as Me
    final selected = items.indexWhere((e) => e.$1 == shell.currentIndex);

    return Scaffold(
      extendBody: true,
      body: AmbientBackground(child: _TabSwitch(index: shell.currentIndex, child: shell)),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
        child: _GlassNavBar(
          index: selected < 0 ? items.length - 1 : selected,
          items: [for (final e in items) (e.$2, e.$3, e.$4)],
          onTap: (i) {
            HapticFeedback.selectionClick();
            final branch = items[i].$1;
            // tapping the active tab pops it back to its root
            shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
          },
        ),
      ),
    );
  }
}

class _GlassNavBar extends StatelessWidget {
  const _GlassNavBar({required this.index, required this.items, required this.onTap});

  final int index;
  final List<(IconData, IconData, String)> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: Radii.brXl,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: 68,
          decoration: BoxDecoration(
            color: Color.alphaBlend(c.glass, c.bg.withValues(alpha: 0.6)),
            borderRadius: Radii.brXl,
            border: Border.all(color: c.glassBorder),
          ),
          child: Stack(
            children: [
              // a soft teal glow that glides to the selected tab
              AnimatedAlign(
                duration: Motion.slow,
                curve: Curves.easeOutBack,
                alignment: AlignmentDirectional(items.length == 1 ? 0 : -1 + 2 * index / (items.length - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / items.length,
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          // a glow suits the dark theme; on light it would read as a blob
                          if (!c.isLight) BoxShadow(color: c.primary.withValues(alpha: 0.35), blurRadius: 32, spreadRadius: 4)
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _NavItem(
                        icon: items[i].$1,
                        activeIcon: items[i].$2,
                        label: items[i].$3,
                        selected: i == index,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.primary : c.onBgMuted;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: Motion.medium,
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
              decoration: BoxDecoration(
                color: selected ? c.tealGlass : Colors.transparent,
                borderRadius: Radii.brPill,
              ),
              child: AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: Motion.medium,
                curve: Curves.easeOutBack,
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  child: Icon(selected ? activeIcon : icon, key: ValueKey(selected), color: color, size: 22),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: color, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cross-fades with a slight zoom when switching tabs. The child (the navigation shell) is never
/// rebuilt or re-keyed, so every tab keeps its scroll position and state.
class _TabSwitch extends StatefulWidget {
  const _TabSwitch({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_TabSwitch> createState() => _TabSwitchState();
}

class _TabSwitchState extends State<_TabSwitch> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: Motion.medium, value: 1);
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final _opacity = Tween<double>(begin: 0.3, end: 1).animate(_curve);
  late final _scale = Tween<double>(begin: 0.985, end: 1).animate(_curve);

  @override
  void didUpdateWidget(_TabSwitch old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: ScaleTransition(scale: _scale, child: widget.child),
      );
}
