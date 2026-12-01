import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';

/// Mirrors server/src/entitlements/features.ts — the server is the source of truth,
/// the app only uses this to decide what to show.
enum Feature {
  habitsMax('habits.max'),
  tasksRecurring('tasks.recurring'),
  goalsMax('goals.max'),
  walletsMax('finance.wallets.max'),
  multiCurrency('finance.multi_currency'),
  budgets('finance.budgets'),
  gymProgression('gym.progression'),
  nutritionMacros('nutrition.macros'),
  reportsAdvanced('reports.advanced'),
  exportData('export.data');

  const Feature(this.key);
  final String key;
}

class FeatureGrant {
  const FeatureGrant({required this.enabled, this.limit});

  final bool enabled;

  /// null = unlimited
  final int? limit;

  static const locked = FeatureGrant(enabled: false);
}

class Entitlements {
  const Entitlements({required this.planId, required Map<String, FeatureGrant> grants}) : _grants = grants;

  final String planId;
  final Map<String, FeatureGrant> _grants;

  static const none = Entitlements(planId: 'free', grants: {});

  /// Guests (no account): the Free plan has every feature, so nothing on the phone is held back.
  static final guest = Entitlements(
    planId: 'free',
    grants: {for (final f in Feature.values) f.key: const FeatureGrant(enabled: true)},
  );

  bool get isPro => planId != 'free';

  FeatureGrant grant(Feature f) => _grants[f.key] ?? FeatureGrant.locked;
  bool can(Feature f) => grant(f).enabled;

  /// true if one more item may be created given the current count
  bool canAddMore(Feature f, int currentCount) {
    final g = grant(f);
    return g.enabled && (g.limit == null || currentCount < g.limit!);
  }

  factory Entitlements.fromJson(Map<String, dynamic> json) {
    final raw = json['entitlements'] as Map<String, dynamic>;
    return Entitlements(
      planId: json['planId'] as String,
      grants: raw.map((key, value) {
        final v = value as Map<String, dynamic>;
        return MapEntry(key, FeatureGrant(enabled: v['enabled'] as bool, limit: v['limit'] as int?));
      }),
    );
  }
}

/// Re-fetched whenever the signed-in user changes.
final entitlementsProvider = FutureProvider<Entitlements>((ref) async {
  final user = await ref.watch(authControllerProvider.future);
  if (user == null) return Entitlements.guest;
  try {
    final json = await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/me/entitlements');
    return Entitlements.fromJson(json);
  } on ApiException catch (e) {
    // offline: Free has every feature, so nothing is lost by assuming it
    if (e.code == ApiErrorCode.network) return Entitlements.guest;
    rethrow;
  }
});
