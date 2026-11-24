import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:growth/core/l10n/locale_controller.dart';
import 'package:growth/core/utils/formatters.dart';
import 'package:growth/core/utils/money.dart';
import 'package:growth/features/finance/domain/finance_models.dart';
import 'package:growth/features/finance/presentation/finance_labels.dart';
import 'package:growth/l10n/generated/app_localizations.dart';

Map<String, dynamic> money(String minor, String currency) => {'amountMinor': minor, 'currency': currency};

void main() {
  final fmt = Fmt(lookupAppLocalizations(const Locale('en')), 'en', DigitStyle.western);

  test('signed money shows direction with a sign, not just color', () {
    expect(fmt.signedMoney(Money(BigInt.from(-1250), Currency.usd)), r'−$12.50');
    expect(fmt.signedMoney(Money(BigInt.from(148500), Currency.iqd)), '+148,500 IQD');
  });

  test('rates are grouped and trimmed', () {
    expect(fmt.rate('1485.00000000'), '1,485');
    expect(fmt.rate('1485.5'), '1,485.5');
    expect(Fmt(fmt.l10n, 'ar', DigitStyle.eastern).rate('1480'), '١,٤٨٠');
  });

  test('overview JSON parses wallets, rate and month totals', () {
    final o = Overview.fromJson({
      'currency': 'USD',
      'rate': {
        'id': 'r',
        'base': 'USD',
        'quote': 'IQD',
        'rate': '1480',
        'effectiveAt': '2026-11-20T08:00:00.000Z',
        'source': 'manual'
      },
      'netWorth': money('100000', 'USD'),
      'wallets': [
        {
          'id': 'w',
          'name': 'Cash',
          'currency': 'IQD',
          'type': 'cash',
          'icon': 'wallet',
          'color': '#45C1BE',
          'sortOrder': 0,
          'archived': false,
          'initialBalance': money('0', 'IQD'),
          'balance': money('740000', 'IQD'),
          'converted': money('50000', 'USD'),
        },
      ],
      'month': {
        'income': money('100000', 'USD'),
        'expense': money('2500', 'USD'),
        'net': money('97500', 'USD'),
        'topExpenses': [
          {
            'category': {'id': 'c', 'key': 'fuel', 'kind': 'expense', 'label': 'Fuel', 'icon': 'fuel', 'custom': false},
            'kind': 'expense',
            'amount': money('2500', 'USD'),
            'share': 1,
          },
        ],
      },
      'unconverted': 0,
    });
    expect(o.rate!.rate, '1480');
    expect(o.wallets.single.balance.amountMinor, BigInt.from(740000));
    expect(o.wallets.single.converted!.currency, Currency.usd);
    expect(o.topExpenses.single.category!.label, 'Fuel');
  });

  test('transaction drafts send clean amounts', () {
    final draft = TxnDraft(type: TxType.expense, walletId: 'w', amount: ' 15,000 ', note: '  ');
    final json = draft.toJson();
    expect(json['amount'], '15000');
    expect(json['note'], isNull);
    expect(json['type'], 'expense');
  });
}
