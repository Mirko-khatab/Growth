import '../../../core/utils/money.dart';

enum WalletType { cash, bank, card, savings, other }

enum TxType { income, expense, transfer, adjustment }

enum Valuation { historical, current }

class FinCategory {
  const FinCategory(
      {required this.id,
      required this.key,
      required this.kind,
      required this.label,
      required this.icon,
      required this.custom});

  final String id;
  final String? key;

  /// income | expense
  final TxType kind;
  final String label;
  final String icon;
  final bool custom;

  factory FinCategory.fromJson(Map<String, dynamic> json) => FinCategory(
        id: json['id'] as String,
        key: json['key'] as String?,
        kind: TxType.values.byName(json['kind'] as String),
        label: json['label'] as String,
        icon: json['icon'] as String,
        custom: json['custom'] as bool,
      );
}

class Wallet {
  const Wallet({
    required this.id,
    required this.name,
    required this.currency,
    required this.type,
    required this.icon,
    required this.color,
    required this.balance,
    this.converted,
  });

  final String id;
  final String name;
  final Currency currency;
  final WalletType type;
  final String icon;
  final String color;
  final Money balance;

  /// balance in the display currency (null if no rate yet)
  final Money? converted;

  factory Wallet.fromJson(Map<String, dynamic> json) => Wallet(
        id: json['id'] as String,
        name: json['name'] as String,
        currency: Currency.fromCode(json['currency'] as String),
        type: WalletType.values.byName(json['type'] as String),
        icon: json['icon'] as String,
        color: json['color'] as String,
        balance: Money.fromJson(json['balance'] as Map<String, dynamic>),
        converted: json['converted'] == null ? null : Money.fromJson(json['converted'] as Map<String, dynamic>),
      );
}

class Txn {
  const Txn({
    required this.id,
    required this.walletId,
    required this.type,
    required this.amount,
    required this.category,
    required this.note,
    required this.occurredAt,
    required this.date,
    required this.transferId,
  });

  final String id;
  final String walletId;
  final TxType type;

  /// signed: + in, − out
  final Money amount;
  final FinCategory? category;
  final String? note;
  final DateTime occurredAt;
  final String date;
  final String? transferId;

  bool get isInflow => amount.amountMinor > BigInt.zero;

  factory Txn.fromJson(Map<String, dynamic> json) => Txn(
        id: json['id'] as String,
        walletId: json['walletId'] as String,
        type: TxType.values.byName(json['type'] as String),
        amount: Money.fromJson(json['amount'] as Map<String, dynamic>),
        category: json['category'] == null ? null : FinCategory.fromJson(json['category'] as Map<String, dynamic>),
        note: json['note'] as String?,
        occurredAt: DateTime.parse(json['occurredAt'] as String).toLocal(),
        date: json['date'] as String,
        transferId: json['transferId'] as String?,
      );
}

class TxnPage {
  const TxnPage(this.items, this.nextCursor);

  final List<Txn> items;
  final String? nextCursor;
}

class FxRate {
  const FxRate({required this.id, required this.rate, required this.effectiveAt, required this.fromExchange});

  final String id;

  /// "1 USD = rate IQD", decimal string
  final String rate;
  final DateTime effectiveAt;
  final bool fromExchange;

  factory FxRate.fromJson(Map<String, dynamic> json) => FxRate(
        id: json['id'] as String,
        rate: json['rate'] as String,
        effectiveAt: DateTime.parse(json['effectiveAt'] as String).toLocal(),
        fromExchange: json['source'] == 'exchange',
      );
}

class CategoryAmount {
  const CategoryAmount({required this.category, required this.kind, required this.amount, required this.share});

  final FinCategory? category;
  final TxType kind;
  final Money amount;
  final double share;

  factory CategoryAmount.fromJson(Map<String, dynamic> json) => CategoryAmount(
        category: json['category'] == null ? null : FinCategory.fromJson(json['category'] as Map<String, dynamic>),
        kind: TxType.values.byName(json['kind'] as String),
        amount: Money.fromJson(json['amount'] as Map<String, dynamic>),
        share: (json['share'] as num).toDouble(),
      );
}

class Overview {
  const Overview({
    required this.currency,
    required this.rate,
    required this.netWorth,
    required this.wallets,
    required this.income,
    required this.expense,
    required this.net,
    required this.topExpenses,
    required this.unconverted,
  });

  final Currency currency;
  final FxRate? rate;
  final Money netWorth;
  final List<Wallet> wallets;
  final Money income;
  final Money expense;
  final Money net;
  final List<CategoryAmount> topExpenses;
  final int unconverted;

  factory Overview.fromJson(Map<String, dynamic> json) {
    final month = json['month'] as Map<String, dynamic>;
    Money m(Object? v) => Money.fromJson(v! as Map<String, dynamic>);
    return Overview(
      currency: Currency.fromCode(json['currency'] as String),
      rate: json['rate'] == null ? null : FxRate.fromJson(json['rate'] as Map<String, dynamic>),
      netWorth: m(json['netWorth']),
      wallets: (json['wallets'] as List<dynamic>).map((e) => Wallet.fromJson(e as Map<String, dynamic>)).toList(),
      income: m(month['income']),
      expense: m(month['expense']),
      net: m(month['net']),
      topExpenses: (month['topExpenses'] as List<dynamic>)
          .map((e) => CategoryAmount.fromJson(e as Map<String, dynamic>))
          .toList(),
      unconverted: json['unconverted'] as int,
    );
  }
}

class PeriodAmounts {
  const PeriodAmounts({required this.period, required this.income, required this.expense});

  /// "YYYY-MM-DD" or "YYYY-MM"
  final String period;
  final Money income;
  final Money expense;
}

class FinanceReport {
  const FinanceReport({
    required this.granularity,
    required this.income,
    required this.expense,
    required this.net,
    required this.byCategory,
    required this.series,
    required this.unconverted,
  });

  /// "day" | "month"
  final String granularity;
  final Money income;
  final Money expense;
  final Money net;
  final List<CategoryAmount> byCategory;
  final List<PeriodAmounts> series;
  final int unconverted;

  factory FinanceReport.fromJson(Map<String, dynamic> json) {
    final totals = json['totals'] as Map<String, dynamic>;
    Money m(Object? v) => Money.fromJson(v! as Map<String, dynamic>);
    return FinanceReport(
      granularity: json['granularity'] as String,
      income: m(totals['income']),
      expense: m(totals['expense']),
      net: m(totals['net']),
      byCategory:
          (json['byCategory'] as List<dynamic>).map((e) => CategoryAmount.fromJson(e as Map<String, dynamic>)).toList(),
      series: (json['series'] as List<dynamic>).map((e) {
        final s = e as Map<String, dynamic>;
        return PeriodAmounts(period: s['period'] as String, income: m(s['income']), expense: m(s['expense']));
      }).toList(),
      unconverted: json['unconverted'] as int,
    );
  }
}

class BudgetStatus {
  const BudgetStatus({required this.category, required this.limit, required this.spent, required this.ratio});

  final FinCategory category;
  final Money limit;
  final Money spent;
  final double ratio;

  factory BudgetStatus.fromJson(Map<String, dynamic> json) => BudgetStatus(
        category: FinCategory.fromJson(json['category'] as Map<String, dynamic>),
        limit: Money.fromJson(json['limit'] as Map<String, dynamic>),
        spent: Money.fromJson(json['spent'] as Map<String, dynamic>),
        ratio: (json['ratio'] as num).toDouble(),
      );
}

/// Editor state for an income / expense.
class TxnDraft {
  TxnDraft({required this.type, this.walletId, this.categoryId, this.amount = '', this.note, DateTime? occurredAt})
      : occurredAt = occurredAt ?? DateTime.now();

  factory TxnDraft.from(Txn t) => TxnDraft(
        type: t.type,
        walletId: t.walletId,
        categoryId: t.category?.id,
        amount: Money(t.amount.amountMinor.abs(), t.amount.currency).decimal,
        note: t.note,
        occurredAt: t.occurredAt,
      );

  TxType type;
  String? walletId;
  String? categoryId;

  /// decimal string as typed
  String amount;
  String? note;
  DateTime occurredAt;

  Map<String, dynamic> toJson() => {
        'walletId': walletId,
        'type': type.name,
        'amount': amount.trim().replaceAll(',', ''),
        'categoryId': categoryId,
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
        'occurredAt': occurredAt.toUtc().toIso8601String(),
      };
}
