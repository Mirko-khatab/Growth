import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/utils/money.dart';
import 'package:growth/features/billing/billing_models.dart';

void main() {
  test('catalog parses products, configured methods, subscription and pending request', () {
    final c = Catalog.fromJson({
      'products': [
        {
          'id': 'pro_monthly',
          'plan': 'pro',
          'days': 31,
          'storeIds': ['growth_pro_monthly'],
          'prices': [
            {'amountMinor': '299', 'currency': 'USD'},
            {'amountMinor': '4000', 'currency': 'IQD'},
          ],
        },
        {
          'id': 'pro_yearly',
          'plan': 'pro',
          'days': 366,
          'storeIds': ['growth_pro_yearly'],
          'prices': [
            {'amountMinor': '2499', 'currency': 'USD'},
          ],
        },
      ],
      'localMethods': [
        {'method': 'fib', 'destination': 'FIB 123'},
        {'method': 'zaincash', 'destination': '0780'},
      ],
      'subscription': {'planId': 'pro', 'provider': 'fib', 'status': 'canceled', 'endsAt': '2026-12-25T12:00:00.000Z'},
      'pendingRequest': {
        'id': 'r1',
        'productId': 'pro_monthly',
        'method': 'zaincash',
        'amount': {'amountMinor': '4000', 'currency': 'IQD'},
        'reference': 'ZC-1',
        'status': 'pending',
        'reviewNote': null,
        'createdAt': '2026-11-24T12:00:00.000Z',
        'reviewedAt': null,
      },
    });

    expect(c.products.map((p) => p.isYearly), [false, true]);
    expect(c.products.first.priceIn(Currency.iqd).amountMinor, BigInt.from(4000));
    // a missing currency falls back to the first listed price
    expect(c.products.last.priceIn(Currency.iqd).currency, Currency.usd);
    expect(c.localMethods.keys, [LocalMethod.fib, LocalMethod.zaincash]);
    expect(c.subscription!.isCanceled, isTrue);
    expect(c.pendingRequest!.method, LocalMethod.zaincash);
  });

  test('empty catalog sections parse to nulls / empty', () {
    final c = Catalog.fromJson({'products': [], 'localMethods': [], 'subscription': null, 'pendingRequest': null});
    expect(c.localMethods, isEmpty);
    expect(c.subscription, isNull);
    expect(c.pendingRequest, isNull);
  });
}
