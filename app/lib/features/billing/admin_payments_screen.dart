import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/error_messages.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/formatters.dart';
import 'billing_data.dart';
import 'billing_models.dart';
import 'local_payment_sheet.dart';

/// Owner screen: confirm local payments arrived, then approve (grants Pro) or reject.
class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  ConsumerState<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  final _busy = <String>{};

  Future<void> _review(PaymentRequest r, {required bool approve}) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(r.id));
    try {
      final repo = ref.read(billingRepositoryProvider);
      await (approve ? repo.approve(r.id) : repo.reject(r.id));
      messenger.showSnackBar(SnackBar(content: Text(approve ? l10n.adminApproved : l10n.adminRejected)));
      ref.invalidate(pendingPaymentsProvider);
      refreshBilling(ref); // in case the admin approved their own payment
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(localizedError(l10n, e))));
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final requests = ref.watch(pendingPaymentsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminTitle)),
      body: AmbientBackground(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(pendingPaymentsProvider.future),
          child: requests.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(children: [
              EmptyState(icon: Icons.cloud_off_rounded, title: localizedError(l10n, e), body: ''),
            ]),
            data: (list) => list.isEmpty
                ? ListView(children: [EmptyState(icon: Icons.task_alt_rounded, title: l10n.adminEmpty, body: '')])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.xxxl),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => Space.gapSm,
                    itemBuilder: (_, i) => _RequestCard(
                      request: list[i],
                      busy: _busy.contains(list[i].id),
                      onApprove: () => _review(list[i], approve: true),
                      onReject: () => _review(list[i], approve: false),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.request, required this.busy, required this.onApprove, required this.onReject});

  final PaymentRequest request;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = ref.fmt(context);
    final r = request;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(r.userName ?? '', style: context.text.titleMedium)),
              Text(fmt.ltr(fmt.money(r.amount)), style: context.text.titleMedium),
            ],
          ),
          Text(r.userEmail ?? '', style: context.text.bodySmall, textDirection: TextDirection.ltr),
          Space.gapSm,
          Text(
            fmt.n(
                '${localMethodLabel(l10n, r.method)} · ${r.productId == 'pro_yearly' ? l10n.payYearly : l10n.payMonthly}'
                ' · ${l10n.dayMonth(r.createdAt)}'),
            style: context.text.bodySmall,
          ),
          SelectableText(r.reference, textDirection: TextDirection.ltr, style: context.text.bodyLarge),
          Space.gapMd,
          Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: busy ? null : onReject, child: Text(l10n.adminReject)),
              ),
              Space.gapSm,
              Expanded(
                child: GradientButton(label: l10n.adminApprove, loading: busy, onPressed: onApprove),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
