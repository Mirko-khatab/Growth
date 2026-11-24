import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart' show Package;

import '../../core/design_system/design_system.dart';
import '../../core/entitlements/entitlement_gate.dart';
import '../../core/entitlements/entitlements.dart';
import '../../core/l10n/error_messages.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../auth/presentation/auth_controller.dart';
import 'billing_data.dart';
import 'billing_models.dart';
import 'local_payment_sheet.dart';

/// Plans and both ways to pay: the app stores (RevenueCat) and local Iraqi methods (admin-approved).
class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  String _productId = 'pro_yearly';
  Currency? _currency;
  bool _busy = false;

  /// Local prices default to dinars for Arabic / Kurdish speakers.
  Currency _currencyOf(BuildContext context) =>
      _currency ?? (Localizations.localeOf(context).languageCode == 'en' ? Currency.usd : Currency.iqd);

  Future<void> _buyInStore(Package pkg) async {
    final userId = ref.read(authControllerProvider).valueOrNull?.id;
    if (userId == null) return;
    setState(() => _busy = true);
    try {
      if (!await StoreBilling.buy(userId, pkg)) return;
      await _awaitServerConfirmation();
      if (mounted) await _celebrate();
    } catch (e) {
      if (mounted) _snack(localizedError(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The store tells the server through a webhook, usually within seconds — poll briefly.
  Future<void> _awaitServerConfirmation() async {
    final repo = ref.read(billingRepositoryProvider);
    for (var i = 0; i < 8; i++) {
      if ((await repo.catalog()).subscription != null) break;
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
    refreshBilling(ref);
  }

  Future<void> _restore() async {
    final userId = ref.read(authControllerProvider).valueOrNull?.id;
    if (userId == null) return;
    setState(() => _busy = true);
    try {
      await StoreBilling.restore(userId);
      await _awaitServerConfirmation();
    } catch (e) {
      if (mounted) _snack(localizedError(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _celebrate() => showCelebration(
        context,
        title: context.l10n.payWelcome,
        body: context.l10n.paySubtitle,
        hero: const Icon(Icons.workspace_premium_rounded, size: 96, color: Colors.white),
      );

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = ref.watch(catalogProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.payTitle)),
      body: AmbientBackground(
        child: catalog.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: ''),
          data: (c) => RefreshIndicator(
            onRefresh: () async => refreshBilling(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.xxxl),
              children: [
                const _Hero(),
                Space.gapLg,
                ..._status(context, c),
                const _Features(),
                Space.gapXl,
                ..._purchase(context, c),
              ].animate(interval: 40.ms).fadeIn(duration: 250.ms),
            ),
          ),
        ),
      ),
    );
  }

  /// Current plan or a payment awaiting approval.
  List<Widget> _status(BuildContext context, Catalog c) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final isPro = ref.watch(entitlementsProvider).valueOrNull?.isPro ?? false;
    final sub = c.subscription;

    final (String title, String? body)? status = switch ((sub, isPro)) {
      (SubscriptionInfo(endsAt: final end?), _) => (
          l10n.payActive,
          fmt.n(sub!.isCanceled
              ? l10n.payCanceledUntil(l10n.dayMonthYear(end))
              : l10n.payActiveUntil(l10n.dayMonthYear(end))),
        ),
      (null, true) => (l10n.payActive, l10n.payLifetime),
      _ => null,
    };
    final pending = c.pendingRequest;

    return [
      if (status != null) _Notice(icon: Icons.verified_rounded, title: status.$1, body: status.$2),
      if (pending != null)
        _Notice(
          icon: Icons.hourglass_top_rounded,
          title: l10n.payPending,
          body: l10n.payPendingBody(fmt.ltr(fmt.money(pending.amount))),
        ),
      if (status != null || pending != null) Space.gapLg,
    ];
  }

  List<Widget> _purchase(BuildContext context, Catalog c) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final packages = ref.watch(storePackagesProvider).valueOrNull ?? const {};
    final currency = _currencyOf(context);
    final hasLocal = c.localMethods.isNotEmpty;
    final product = c.products.firstWhere((p) => p.id == _productId, orElse: () => c.products.first);
    final storePkg = packages[product.id];

    if (packages.isEmpty && !hasLocal) {
      return [Text(l10n.payNoMethods, textAlign: TextAlign.center, style: context.text.bodyMedium)];
    }

    // store prices are already localized by Google / Apple; local prices come from our catalog
    String priceOf(Product p) => packages[p.id]?.storeProduct.priceString ?? fmt.money(p.priceIn(currency));

    return [
      if (hasLocal && packages.isEmpty) ...[
        SegmentedButton<Currency>(
          showSelectedIcon: false,
          segments: [for (final cur in Currency.values) ButtonSegment(value: cur, label: Text(cur.code))],
          selected: {currency},
          onSelectionChanged: (s) => setState(() => _currency = s.first),
        ),
        Space.gapMd,
      ],
      for (final p in c.products) ...[
        _PlanOption(
          product: p,
          price: fmt.ltr(priceOf(p)),
          badge: switch (p.isYearly ? _yearlySaving(c.products, currency) : null) {
            final pct? => fmt.n(l10n.paySave(pct)),
            null => null,
          },
          selected: p.id == product.id,
          onTap: () => setState(() => _productId = p.id),
        ),
        Space.gapSm,
      ],
      Space.gapMd,
      if (storePkg != null)
        GradientButton(
          label: l10n.paySubscribe,
          icon: Icons.workspace_premium_rounded,
          loading: _busy,
          onPressed: () => _buyInStore(storePkg),
        ),
      if (hasLocal) ...[
        Space.gapSm,
        OutlinedButton.icon(
          onPressed: _busy || c.pendingRequest != null
              ? null
              : () => showLocalPaymentSheet(context, product: product, currency: currency, methods: c.localMethods),
          icon: const Icon(Icons.account_balance_wallet_rounded),
          label: Text(l10n.payLocalTitle),
        ),
      ],
      if (StoreBilling.isAvailable) TextButton(onPressed: _busy ? null : _restore, child: Text(l10n.payRestore)),
    ];
  }

  /// Yearly vs twelve monthly payments, in whole percent.
  static int? _yearlySaving(List<Product> products, Currency currency) {
    final monthly = products.where((p) => !p.isYearly).firstOrNull;
    final yearly = products.where((p) => p.isYearly).firstOrNull;
    if (monthly == null || yearly == null) return null;
    final m = monthly.priceIn(currency).amountMinor.toDouble() * 12;
    final y = yearly.priceIn(currency).amountMinor.toDouble();
    final pct = ((1 - y / m) * 100).floor();
    return pct > 0 ? pct : null;
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Space.gapMd,
        Transform.scale(scale: 1.6, child: const ProBadge()),
        Space.gapLg,
        Text(context.l10n.paySubtitle, textAlign: TextAlign.center, style: context.text.titleMedium),
      ],
    );
  }
}

class _Features extends StatelessWidget {
  const _Features();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final features = [
      (Icons.local_fire_department_rounded, l10n.payFeatHabits),
      (Icons.insights_rounded, l10n.payFeatReports),
      (Icons.account_balance_wallet_rounded, l10n.payFeatMoney),
      (Icons.fitness_center_rounded, l10n.payFeatGym),
      (Icons.restaurant_rounded, l10n.payFeatNutrition),
      (Icons.repeat_rounded, l10n.payFeatRecurring),
      (Icons.ios_share_rounded, l10n.payFeatExport),
    ];
    return GlassCard(
      child: Column(
        children: [
          for (final (icon, label) in features)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xs),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: c.primary),
                  Space.gapMd,
                  Expanded(child: Text(label, style: context.text.bodyMedium)),
                  Icon(Icons.check_rounded, size: 18, color: c.primary),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanOption extends StatelessWidget {
  const _PlanOption({
    required this.product,
    required this.price,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final Product product;
  final String price;
  final bool selected;
  final VoidCallback onTap;

  /// e.g. "Save 30%"
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return AnimatedContainer(
      duration: Motion.fast,
      decoration: BoxDecoration(
        borderRadius: Radii.brLg,
        border: Border.all(color: selected ? c.primary : Colors.transparent, width: 2),
      ),
      child: GlassCard(
        tinted: selected,
        onTap: onTap,
        child: Row(
          children: [
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: c.primary),
            Space.gapMd,
            Expanded(
              child: Text(product.isYearly ? l10n.payYearly : l10n.payMonthly, style: context.text.titleMedium),
            ),
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xxs),
                decoration: BoxDecoration(gradient: c.fireGradient, borderRadius: Radii.brPill),
                child: Text(
                  badge!,
                  style: context.text.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                ),
              ),
              Space.gapSm,
            ],
            Text.rich(
              TextSpan(children: [
                TextSpan(text: price, style: context.text.titleMedium),
                TextSpan(
                  text: ' ${product.isYearly ? l10n.payPerYear : l10n.payPerMonth}',
                  style: context.text.bodySmall,
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, this.body});

  final IconData icon;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      tinted: true,
      child: Row(
        children: [
          Icon(icon, color: context.colors.primary),
          Space.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleMedium),
                if (body != null) Text(body!, style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
