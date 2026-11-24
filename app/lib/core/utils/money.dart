/// Mirrors server/src/core/money.ts: integer minor units + currency, never doubles.
enum Currency {
  usd('USD', 2),
  iqd('IQD', 0);

  const Currency(this.code, this.decimals);
  final String code;
  final int decimals;

  static Currency fromCode(String code) =>
      Currency.values.firstWhere((c) => c.code == code, orElse: () => Currency.usd);
}

class Money {
  const Money(this.amountMinor, this.currency);

  final BigInt amountMinor;
  final Currency currency;

  /// The API sends minor amounts as strings so 64-bit values survive JSON.
  factory Money.fromJson(Map<String, dynamic> json) => Money(
        BigInt.parse(json['amountMinor'].toString()),
        Currency.fromCode(json['currency'] as String),
      );

  /// "12.5" → 1250 cents. Returns null when the text isn't a valid amount for the currency.
  static Money? tryParse(String input, Currency currency) {
    final text = input.trim().replaceAll(',', '');
    final match = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(text);
    if (match == null) return null;
    final frac = match.group(2) ?? '';
    if (frac.length > currency.decimals) return null;
    return Money(BigInt.parse(match.group(1)! + frac.padRight(currency.decimals, '0')), currency);
  }

  /// Decimal string for the API: { amount: "12.50", currency: "USD" }
  String get decimal {
    final digits = amountMinor.abs().toString().padLeft(currency.decimals + 1, '0');
    final whole = currency.decimals == 0 ? digits : digits.substring(0, digits.length - currency.decimals);
    final frac = currency.decimals == 0 ? '' : '.${digits.substring(digits.length - currency.decimals)}';
    return '${amountMinor.isNegative ? '-' : ''}$whole$frac';
  }

  Map<String, dynamic> toInputJson() => {'amount': decimal, 'currency': currency.code};

  /// "$1,234.50" / "15,000 IQD" / "15,000 د.ع" — digits are localized separately by the caller.
  String format(String languageCode) {
    final parts = decimal.replaceFirst('-', '').split('.');
    final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    final number = parts.length > 1 ? '$grouped.${parts[1]}' : grouped;
    final sign = amountMinor.isNegative ? '-' : '';
    return switch (currency) {
      Currency.usd => '$sign\$$number',
      Currency.iqd => '$sign$number ${languageCode == 'en' ? 'IQD' : 'د.ع'}',
    };
  }
}
