import '../../core/utils/money.dart';

/// Mirrors server/src/modules/billing/billing.domain.ts.
enum LocalMethod {
  fib,
  zaincash,
  fastpay,
  cash;

  static LocalMethod fromName(String name) => values.byName(name);
}

class Product {
  const Product({required this.id, required this.days, required this.storeIds, required this.prices});

  /// "pro_monthly" / "pro_yearly"
  final String id;
  final int days;
  final List<String> storeIds;
  final List<Money> prices;

  bool get isYearly => days > 31;

  Money priceIn(Currency currency) => prices.firstWhere((p) => p.currency == currency, orElse: () => prices.first);

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: json['id'] as String,
        days: json['days'] as int,
        storeIds: (json['storeIds'] as List).cast<String>(),
        prices: [for (final p in json['prices'] as List) Money.fromJson(p as Map<String, dynamic>)],
      );
}

class SubscriptionInfo {
  const SubscriptionInfo({required this.status, required this.provider, this.endsAt});

  final String status;
  final String provider;
  final DateTime? endsAt;

  bool get isCanceled => status == 'canceled';

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) => SubscriptionInfo(
        status: json['status'] as String,
        provider: json['provider'] as String,
        endsAt: json['endsAt'] == null ? null : DateTime.parse(json['endsAt'] as String).toLocal(),
      );
}

class PaymentRequest {
  const PaymentRequest({
    required this.id,
    required this.productId,
    required this.method,
    required this.amount,
    required this.reference,
    required this.status,
    required this.createdAt,
    this.userName,
    this.userEmail,
  });

  final String id;
  final String productId;
  final LocalMethod method;
  final Money amount;
  final String reference;
  final String status;
  final DateTime createdAt;

  /// only present in the admin list
  final String? userName;
  final String? userEmail;

  factory PaymentRequest.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>?;
    return PaymentRequest(
      id: json['id'] as String,
      productId: json['productId'] as String,
      method: LocalMethod.fromName(json['method'] as String),
      amount: Money.fromJson(json['amount'] as Map<String, dynamic>),
      reference: json['reference'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      userName: user?['displayName'] as String?,
      userEmail: user?['email'] as String?,
    );
  }
}

/// Everything the paywall needs in one request.
class Catalog {
  const Catalog({required this.products, required this.localMethods, this.subscription, this.pendingRequest});

  final List<Product> products;

  /// method → where to send the money (account / phone number / note)
  final Map<LocalMethod, String> localMethods;
  final SubscriptionInfo? subscription;
  final PaymentRequest? pendingRequest;

  factory Catalog.fromJson(Map<String, dynamic> json) => Catalog(
        products: [for (final p in json['products'] as List) Product.fromJson(p as Map<String, dynamic>)],
        localMethods: {
          for (final m in (json['localMethods'] as List).cast<Map<String, dynamic>>())
            LocalMethod.fromName(m['method'] as String): m['destination'] as String,
        },
        subscription: json['subscription'] == null
            ? null
            : SubscriptionInfo.fromJson(json['subscription'] as Map<String, dynamic>),
        pendingRequest: json['pendingRequest'] == null
            ? null
            : PaymentRequest.fromJson(json['pendingRequest'] as Map<String, dynamic>),
      );
}
