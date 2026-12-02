import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/ads/ads_service.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/modules/modules.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/theme_mode_controller.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../../core/entitlements/entitlement_gate.dart';
import '../../../core/entitlements/entitlements.dart';
import '../../reviews/export_sheet.dart';
import 'delete_account_sheet.dart';
import '../../shell/tab_page.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(authControllerProvider).valueOrNull;
    final selectedLocale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final digits = ref.watch(digitStyleProvider);
    final isPro = ref.watch(entitlementsProvider).valueOrNull?.isPro ?? false;
    final modules = ref.watch(modulesProvider);

    return TabPage(
      title: l10n.navMe,
      slivers: [
        if (user != null)
          SliverToBoxAdapter(
            child: GlassCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: context.colors.tealGlass,
                    child: Text(
                      user.displayName.characters.first.toUpperCase(),
                      style: context.text.titleLarge?.copyWith(color: context.colors.primary),
                    ),
                  ),
                  Space.gapMd,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user.displayName, style: context.text.titleMedium),
                        Text(user.email, style: context.text.bodySmall, textDirection: TextDirection.ltr),
                        Space.gapXs,
                        const SyncStatusLine(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          const SliverToBoxAdapter(child: _GuestCard()),
        const SliverToBoxAdapter(child: Space.gapMd),
        SliverToBoxAdapter(
          child: GlassCard(
            tinted: !isPro,
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.workspace_premium_rounded, color: context.colors.primary),
                  title: Text(l10n.settingsPlan, style: context.text.bodyLarge),
                  trailing: isPro ? Text(l10n.planPro, style: context.text.titleSmall) : const ProBadge(),
                  onTap: () => context.push(Routes.paywall),
                ),
                if (user?.isAdmin ?? false)
                  _Link(icon: Icons.fact_check_rounded, label: l10n.adminTitle, route: Routes.adminPayments),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: l10n.meSectionTools)),
        SliverToBoxAdapter(
          child: GlassCard(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Column(
              children: [
                _Link(icon: Icons.medication_rounded, label: l10n.medsTitle, route: Routes.medications),
                _Link(icon: Icons.menu_book_rounded, label: l10n.journalTitle, route: Routes.journal),
                _Link(icon: Icons.flag_rounded, label: l10n.goalsTitle, route: Routes.goals),
                _Link(icon: Icons.insights_rounded, label: l10n.reviewTitle, route: Routes.review),
                // exports come from the server, so they need an account
                if (user != null)
                  ListTile(
                    leading: Icon(Icons.ios_share_rounded, color: context.colors.primary),
                    title: Text(l10n.exportTitle, style: context.text.bodyLarge),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showExportSheet(context),
                  ),
                if (!isPro) const _AdPrivacyChoices(),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: l10n.modulesTitle)),
        SliverToBoxAdapter(
          child: GlassCard(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
                  child: Text(l10n.modulesBody, style: context.text.bodySmall),
                ),
                for (final (module, icon, label) in [
                  (AppModule.finance, Icons.account_balance_wallet_rounded, l10n.moduleFinance),
                  (AppModule.gym, Icons.fitness_center_rounded, l10n.moduleGym),
                ])
                  SwitchListTile(
                    secondary: Icon(icon, color: context.colors.primary),
                    title: Text(label, style: context.text.bodyLarge),
                    value: modules.contains(module),
                    onChanged: (on) => ref.read(modulesProvider.notifier).set(module, on),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: l10n.settingsLanguage)),
        SliverToBoxAdapter(
          child: GlassCard(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Column(
              children: [
                _Choice(
                  label: l10n.languageSystem,
                  selected: selectedLocale == null,
                  onTap: () => ref.read(localeControllerProvider.notifier).set(null),
                ),
                for (final locale in AppLocales.supported)
                  _Choice(
                    label: AppLocales.nativeName(locale),
                    selected: selectedLocale == locale,
                    onTap: () => ref.read(localeControllerProvider.notifier).set(locale),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: l10n.settingsTheme)),
        SliverToBoxAdapter(
          child: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: ThemeMode.dark, label: Text(l10n.themeDark), icon: const Icon(Icons.dark_mode_rounded)),
              ButtonSegment(
                  value: ThemeMode.light, label: Text(l10n.themeLight), icon: const Icon(Icons.light_mode_rounded)),
              ButtonSegment(
                  value: ThemeMode.system,
                  label: Text(l10n.themeSystem),
                  icon: const Icon(Icons.brightness_auto_rounded)),
            ],
            selected: {themeMode},
            onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapXl),
        SliverToBoxAdapter(child: SectionHeader(title: l10n.settingsDigits)),
        SliverToBoxAdapter(
          child: SegmentedButton<DigitStyle>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: DigitStyle.western, label: Text(l10n.digitsWestern)),
              ButtonSegment(value: DigitStyle.eastern, label: Text(l10n.digitsEastern)),
            ],
            selected: {digits},
            onSelectionChanged: (s) => ref.read(digitStyleProvider.notifier).set(s.first),
          ),
        ),
        const SliverToBoxAdapter(child: Space.gapXxl),
        if (user != null) ...[
        SliverToBoxAdapter(
          child: GlassCard(
            onTap: () => ref.read(authControllerProvider.notifier).logout(),
            child: Row(
              children: [
                Icon(Icons.logout_rounded, color: context.colors.danger),
                Space.gapMd,
                Text(l10n.authLogout, style: context.text.titleMedium?.copyWith(color: context.colors.danger)),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Center(
            child: TextButton(
              onPressed: () => showDeleteAccountSheet(context),
              style: TextButton.styleFrom(foregroundColor: context.colors.onBgMuted),
              child: Text(l10n.deleteAccount),
            ),
          ),
        ),
        ],
      ],
    );
  }
}

/// Required by Google's consent rules (EEA / UK / Switzerland): a way to change ad consent later.
/// Hidden everywhere it isn't required.
class _AdPrivacyChoices extends ConsumerWidget {
  const _AdPrivacyChoices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ads = ref.watch(adsServiceProvider);
    return FutureBuilder<bool>(
      future: ads.privacyOptionsRequired().catchError((_) => false),
      builder: (context, snap) => snap.data != true
          ? const SizedBox.shrink()
          : ListTile(
              leading: Icon(Icons.privacy_tip_outlined, color: context.colors.primary),
              title: Text(context.l10n.adPrivacyChoices, style: context.text.bodyLarge),
              onTap: ads.showPrivacyOptions,
            ),
    );
  }
}

/// Shown instead of the profile while using the app without an account.
class _GuestCard extends StatelessWidget {
  const _GuestCard();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GlassCard(
      tinted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.phone_iphone_rounded, color: context.colors.primary),
              Space.gapMd,
              Expanded(child: Text(l10n.guestTitle, style: context.text.titleMedium)),
            ],
          ),
          Space.gapSm,
          Text(l10n.guestBody, style: context.text.bodySmall),
          Space.gapLg,
          GradientButton(label: l10n.accountCreateFree, onPressed: () => context.push(Routes.register)),
          TextButton(onPressed: () => context.push(Routes.login), child: Text(l10n.accountHaveOne)),
        ],
      ),
    );
  }
}

/// "Backed up" / "Offline — …" under the profile.
class SyncStatusLine extends ConsumerWidget {
  const SyncStatusLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.colors;
    final verified = ref.watch(authControllerProvider.select((a) => a.valueOrNull?.emailVerified ?? false));
    final engine = ref.watch(syncEngineProvider);
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: engine.status,
      builder: (context, status, _) {
        final (icon, text, color) = !verified
            ? (Icons.mark_email_unread_outlined, l10n.syncNotVerified, c.onBgMuted)
            : switch (status) {
                SyncStatus.idle => (Icons.cloud_done_outlined, l10n.syncSynced, c.primary),
                SyncStatus.syncing => (Icons.cloud_sync_outlined, l10n.syncSyncing, c.onBgMuted),
                SyncStatus.offline => (Icons.cloud_off_outlined, l10n.syncOffline, c.onBgMuted),
                SyncStatus.error => (Icons.sync_problem_outlined, l10n.syncError, c.danger),
              };
        return Row(
          children: [
            Icon(icon, size: 14, color: color),
            Space.gapXs,
            Flexible(child: Text(text, style: context.text.labelSmall?.copyWith(color: color))),
          ],
        );
      },
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.icon, required this.label, required this.route});

  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: context.colors.primary),
      title: Text(label, style: context.text.bodyLarge),
      trailing: Icon(context.isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded),
      onTap: () => context.push(route),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListTile(
      onTap: onTap,
      title: Text(label, style: context.text.bodyLarge),
      trailing: AnimatedSwitcher(
        duration: Motion.fast,
        child: selected
            ? Icon(Icons.check_circle_rounded, key: const ValueKey(true), color: c.primary)
            : const SizedBox(key: ValueKey(false), width: 24),
      ),
    );
  }
}
