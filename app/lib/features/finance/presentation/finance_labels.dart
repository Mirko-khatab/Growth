import '../../../core/utils/formatters.dart';
import '../../../core/utils/money.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/finance_models.dart';

extension FinanceLabels on AppLocalizations {
  String walletType(WalletType t) => switch (t) {
        WalletType.cash => walletCash,
        WalletType.bank => walletBank,
        WalletType.card => walletCard,
        WalletType.savings => walletSavings,
        WalletType.other => walletOther,
      };

  String txType(TxType t) => switch (t) {
        TxType.income => finIncome,
        TxType.expense => finExpense,
        TxType.transfer => finTransfer,
        TxType.adjustment => finAdjustment,
      };
}

extension MoneyFmt on Fmt {
  /// Money with an explicit sign ("+$12.50", "−15,000 IQD") for transaction lists.
  String signedMoney(Money m) {
    final sign = m.amountMinor > BigInt.zero ? '+' : (m.amountMinor < BigInt.zero ? '−' : '');
    return '$sign${money(Money(m.amountMinor.abs(), m.currency))}';
  }

  /// Exchange rates are shown with grouping and at most two decimals ("1,485.5").
  String rate(String decimal) {
    final value = double.tryParse(decimal) ?? 0;
    final fixed = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    final parts = fixed.split('.');
    final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return n(parts.length > 1 ? '$grouped.${parts[1]}' : grouped);
  }
}
