import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../app/env.dart';
import '../../core/entitlements/entitlements.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/money.dart';
import '../auth/presentation/auth_controller.dart';
import 'billing_models.dart';

class BillingRepository {
  BillingRepository(this._api);

  final ApiClient _api;

  Future<Catalog> catalog() async => Catalog.fromJson(await _api.get<Map<String, dynamic>>('/billing/catalog'));

  Future<PaymentRequest> requestLocal({
    required String productId,
    required LocalMethod method,
    required Currency currency,
    required String reference,
  }) async =>
      PaymentRequest.fromJson(await _api.post<Map<String, dynamic>>('/billing/requests', body: {
        'productId': productId,
        'method': method.name,
        'currency': currency.code,
        'reference': reference,
      }));

  // ─────────── admin ───────────

  Future<List<PaymentRequest>> pendingRequests() async => [
        for (final r in await _api.get<List<dynamic>>('/admin/payment-requests'))
          PaymentRequest.fromJson(r as Map<String, dynamic>),
      ];

  Future<void> approve(String id) => _api.post<dynamic>('/admin/payment-requests/$id/approve');

  Future<void> reject(String id) => _api.post<dynamic>('/admin/payment-requests/$id/reject', body: const {});
}

final billingRepositoryProvider = Provider<BillingRepository>((ref) => BillingRepository(ref.watch(apiClientProvider)));

final catalogProvider = FutureProvider.autoDispose<Catalog>((ref) async {
  await ref.watch(authControllerProvider.future);
  return ref.read(billingRepositoryProvider).catalog();
});

final pendingPaymentsProvider = FutureProvider.autoDispose<List<PaymentRequest>>(
  (ref) => ref.read(billingRepositoryProvider).pendingRequests(),
);

/// After any purchase / approval: refresh what the app unlocks and what the paywall shows.
void refreshBilling(WidgetRef ref) => ref
  ..invalidate(entitlementsProvider)
  ..invalidate(catalogProvider);

/// App Store / Google Play through RevenueCat. Purchases are attributed to our user id, and
/// RevenueCat's webhook tells the server — the server stays the only source of truth for Pro.
class StoreBilling {
  StoreBilling._();

  static String get _apiKey => Platform.isIOS ? Env.revenueCatIosKey : Env.revenueCatAndroidKey;

  /// Store billing is off until RevenueCat keys are passed with --dart-define.
  static bool get isAvailable => _apiKey.isNotEmpty && (Platform.isAndroid || Platform.isIOS);

  static String? _configuredFor;

  static Future<void> _ensure(String userId) async {
    if (_configuredFor == userId) return;
    if (_configuredFor == null) {
      await Purchases.configure(PurchasesConfiguration(_apiKey)..appUserID = userId);
    } else {
      await Purchases.logIn(userId);
    }
    _configuredFor = userId;
  }

  /// Store packages keyed by our product id, with the store's localized price.
  static Future<Map<String, Package>> packages(String userId, List<Product> products) async {
    await _ensure(userId);
    final offering = (await Purchases.getOfferings()).current;
    if (offering == null) return const {};
    return {
      for (final pkg in offering.availablePackages)
        for (final p in products)
          if (p.storeIds.contains(pkg.storeProduct.identifier.split(':').first)) p.id: pkg,
    };
  }

  /// true when bought, false when the user cancelled the store sheet.
  static Future<bool> buy(String userId, Package pkg) async {
    await _ensure(userId);
    try {
      await Purchases.purchase(PurchaseParams.package(pkg));
      return true;
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) == PurchasesErrorCode.purchaseCancelledError) return false;
      rethrow;
    }
  }

  static Future<void> restore(String userId) async {
    await _ensure(userId);
    await Purchases.restorePurchases();
  }
}

/// Store packages for the paywall; empty when store billing isn't configured.
final storePackagesProvider = FutureProvider.autoDispose<Map<String, Package>>((ref) async {
  if (!StoreBilling.isAvailable) return const {};
  final user = await ref.watch(authControllerProvider.future);
  final catalog = await ref.watch(catalogProvider.future);
  if (user == null) return const {};
  return StoreBilling.packages(user.id, catalog.products);
});
