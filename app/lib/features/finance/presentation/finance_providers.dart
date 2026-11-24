import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/locale_controller.dart';
import '../../../core/storage/preferences.dart';
import '../../../core/utils/money.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/finance_repository.dart';
import '../domain/finance_models.dart';

/// Which currency totals are shown in. Saved per device; flipping it is one tap on the Money tab.
class DisplayCurrencyController extends Notifier<Currency> {
  static const _key = 'finance.displayCurrency';

  @override
  Currency build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_key);
    if (saved != null) return Currency.fromCode(saved);
    return Currency.fromCode(ref.watch(authControllerProvider).valueOrNull?.reportingCurrency ?? 'USD');
  }

  Future<void> set(Currency currency) async {
    state = currency;
    await ref.read(sharedPreferencesProvider).setString(_key, currency.code);
  }
}

final displayCurrencyProvider = NotifierProvider<DisplayCurrencyController, Currency>(DisplayCurrencyController.new);

final overviewProvider = FutureProvider.autoDispose<Overview>((ref) async {
  await ref.watch(authControllerProvider.future);
  ref.watch(effectiveLocaleProvider); // category labels are localized server-side
  return ref.read(financeRepositoryProvider).overview(ref.watch(displayCurrencyProvider));
});

/// Wallets with balances, taken from the overview (no extra request).
final walletsProvider =
    Provider.autoDispose<List<Wallet>>((ref) => ref.watch(overviewProvider).valueOrNull?.wallets ?? const []);

final financeCategoriesProvider = FutureProvider<List<FinCategory>>((ref) async {
  await ref.watch(authControllerProvider.future);
  ref.watch(effectiveLocaleProvider);
  return ref.read(financeRepositoryProvider).categories();
});

final ratesProvider = FutureProvider.autoDispose<List<FxRate>>((ref) => ref.read(financeRepositoryProvider).rates());

typedef ReportKey = ({String from, String to, Valuation valuation});

final financeReportProvider = FutureProvider.autoDispose.family<FinanceReport, ReportKey>((ref, key) {
  ref.watch(effectiveLocaleProvider);
  return ref.read(financeRepositoryProvider).report(
        from: key.from,
        to: key.to,
        valuation: key.valuation,
        currency: ref.watch(displayCurrencyProvider),
      );
});

final budgetsProvider = FutureProvider.autoDispose.family<List<BudgetStatus>, String>((ref, month) {
  ref.watch(effectiveLocaleProvider);
  return ref.read(financeRepositoryProvider).budgets(month);
});

/// Paged transaction history (cursor-based), optionally for one wallet.
class TransactionsController extends AutoDisposeFamilyAsyncNotifier<List<Txn>, String?> {
  String? _cursor;
  bool _loadingMore = false;

  bool get hasMore => _cursor != null;

  @override
  Future<List<Txn>> build(String? walletId) async {
    final page = await ref.read(financeRepositoryProvider).transactions(walletId: walletId);
    _cursor = page.nextCursor;
    return page.items;
  }

  /// Appends the next page; safe to call repeatedly from a scroll listener.
  Future<void> loadMore() async {
    if (_loadingMore || _cursor == null || state.isLoading) return;
    _loadingMore = true;
    try {
      final page = await ref.read(financeRepositoryProvider).transactions(walletId: arg, cursor: _cursor);
      _cursor = page.nextCursor;
      state = AsyncData([...state.valueOrNull ?? const [], ...page.items]);
    } finally {
      _loadingMore = false;
    }
  }
}

final transactionsProvider =
    AsyncNotifierProvider.autoDispose.family<TransactionsController, List<Txn>, String?>(TransactionsController.new);

/// Every finance write goes through here, so the views that depend on it refresh — and nothing else.
class FinanceActions {
  FinanceActions(this._ref);

  final Ref _ref;

  FinanceRepository get _repo => _ref.read(financeRepositoryProvider);

  void _moneyChanged() {
    _ref
      ..invalidate(overviewProvider)
      ..invalidate(transactionsProvider)
      ..invalidate(financeReportProvider)
      ..invalidate(budgetsProvider);
  }

  Future<void> saveTransaction(TxnDraft draft, {String? id}) async {
    id == null ? await _repo.createTransaction(draft) : await _repo.updateTransaction(id, draft);
    _moneyChanged();
  }

  Future<void> deleteTransaction(String id) async {
    await _repo.deleteTransaction(id);
    _moneyChanged();
  }

  Future<void> transfer({
    required String fromWalletId,
    required String toWalletId,
    required String amount,
    String? receivedAmount,
    String? note,
  }) async {
    await _repo.transfer(
        fromWalletId: fromWalletId, toWalletId: toWalletId, amount: amount, receivedAmount: receivedAmount, note: note);
    _moneyChanged();
    _ref.invalidate(ratesProvider); // an exchange records the rate you got
  }

  Future<void> createWallet({
    required String name,
    required Currency currency,
    required WalletType type,
    required String initialBalance,
    required String color,
  }) async {
    await _repo.createWallet(name: name, currency: currency, type: type, initialBalance: initialBalance, color: color);
    _ref.invalidate(overviewProvider);
  }

  Future<void> updateWallet(String id, Map<String, dynamic> patch) async {
    await _repo.updateWallet(id, patch);
    _ref.invalidate(overviewProvider);
  }

  Future<void> deleteWallet(String id) async {
    await _repo.deleteWallet(id);
    _moneyChanged();
  }

  Future<void> adjustBalance(String id, String balance) async {
    await _repo.adjustBalance(id, balance);
    _moneyChanged();
  }

  Future<void> addRate(String rate) async {
    await _repo.addRate(rate);
    _ref
      ..invalidate(ratesProvider)
      ..invalidate(overviewProvider)
      ..invalidate(financeReportProvider);
  }

  Future<void> deleteRate(String id) async {
    await _repo.deleteRate(id);
    _ref
      ..invalidate(ratesProvider)
      ..invalidate(overviewProvider)
      ..invalidate(financeReportProvider);
  }

  Future<FinCategory> addCategory(TxType kind, String name) async {
    final category = await _repo.addCategory(kind, name);
    _ref.invalidate(financeCategoriesProvider);
    return category;
  }

  Future<void> setBudget(String categoryId, Money limit) async {
    await _repo.setBudget(categoryId, limit);
    _ref.invalidate(budgetsProvider);
  }

  Future<void> deleteBudget(String categoryId) async {
    await _repo.deleteBudget(categoryId);
    _ref.invalidate(budgetsProvider);
  }
}

final financeActionsProvider = Provider<FinanceActions>(FinanceActions.new);
