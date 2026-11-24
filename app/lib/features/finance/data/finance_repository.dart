import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/money.dart';
import '../domain/finance_models.dart';

class FinanceRepository {
  FinanceRepository(this._api);

  final ApiClient _api;
  static const _uuid = Uuid();
  static const _base = '/finance';

  Future<Overview> overview(Currency currency) async =>
      Overview.fromJson(await _api.get<Map<String, dynamic>>('$_base/overview', query: {'currency': currency.code}));

  Future<FinanceReport> report({
    required String from,
    required String to,
    required Currency currency,
    required Valuation valuation,
  }) async =>
      FinanceReport.fromJson(await _api.get<Map<String, dynamic>>(
        '$_base/reports',
        query: {'from': from, 'to': to, 'currency': currency.code, 'valuation': valuation.name},
      ));

  // ── transactions ──
  Future<TxnPage> transactions({String? walletId, String? cursor, int limit = 30}) async {
    final data = await _api.get<Map<String, dynamic>>('$_base/transactions', query: {
      'limit': '$limit',
      if (walletId != null) 'walletId': walletId,
      if (cursor != null) 'cursor': cursor,
    });
    return TxnPage(
      (data['items'] as List<dynamic>).map((e) => Txn.fromJson(e as Map<String, dynamic>)).toList(),
      data['nextCursor'] as String?,
    );
  }

  Future<Txn> createTransaction(TxnDraft draft) async => Txn.fromJson(
        await _api.post<Map<String, dynamic>>('$_base/transactions', body: {'id': _uuid.v7(), ...draft.toJson()}),
      );

  Future<Txn> updateTransaction(String id, TxnDraft draft) async =>
      Txn.fromJson(await _api.patch<Map<String, dynamic>>('$_base/transactions/$id', body: draft.toJson()));

  Future<void> deleteTransaction(String id) => _api.delete<void>('$_base/transactions/$id');

  Future<void> transfer({
    required String fromWalletId,
    required String toWalletId,
    required String amount,
    String? receivedAmount,
    String? note,
    DateTime? occurredAt,
  }) =>
      _api.post<void>('$_base/transfers', body: {
        'id': _uuid.v7(),
        'fromWalletId': fromWalletId,
        'toWalletId': toWalletId,
        'amount': amount,
        if (receivedAmount != null) 'receivedAmount': receivedAmount,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        if (occurredAt != null) 'occurredAt': occurredAt.toUtc().toIso8601String(),
      });

  // ── wallets ──
  Future<void> createWallet({
    required String name,
    required Currency currency,
    required WalletType type,
    required String initialBalance,
    required String color,
  }) =>
      _api.post<void>('$_base/wallets', body: {
        'id': _uuid.v7(),
        'name': name,
        'currency': currency.code,
        'type': type.name,
        'initialBalance': initialBalance,
        'color': color,
      });

  Future<void> updateWallet(String id, Map<String, dynamic> patch) =>
      _api.patch<void>('$_base/wallets/$id', body: patch);

  Future<void> deleteWallet(String id) => _api.delete<void>('$_base/wallets/$id');

  Future<void> adjustBalance(String id, String balance) =>
      _api.post<void>('$_base/wallets/$id/adjust', body: {'balance': balance});

  // ── rates ──
  Future<List<FxRate>> rates() async =>
      (await _api.get<List<dynamic>>('$_base/rates')).map((e) => FxRate.fromJson(e as Map<String, dynamic>)).toList();

  Future<void> addRate(String rate) => _api.post<void>('$_base/rates', body: {'rate': rate});

  Future<void> deleteRate(String id) => _api.delete<void>('$_base/rates/$id');

  // ── categories ──
  Future<List<FinCategory>> categories() async => (await _api.get<List<dynamic>>('$_base/categories'))
      .map((e) => FinCategory.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<FinCategory> addCategory(TxType kind, String name) async => FinCategory.fromJson(
        await _api
            .post<Map<String, dynamic>>('$_base/categories', body: {'id': _uuid.v7(), 'kind': kind.name, 'name': name}),
      );

  // ── budgets ──
  Future<List<BudgetStatus>> budgets(String month) async {
    final data = await _api.get<Map<String, dynamic>>('$_base/budgets', query: {'month': month});
    return (data['items'] as List<dynamic>).map((e) => BudgetStatus.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> setBudget(String categoryId, Money limit) =>
      _api.put<void>('$_base/budgets/$categoryId', body: {'amount': limit.decimal, 'currency': limit.currency.code});

  Future<void> deleteBudget(String categoryId) => _api.delete<void>('$_base/budgets/$categoryId');
}

final financeRepositoryProvider = Provider<FinanceRepository>((ref) => FinanceRepository(ref.watch(apiClientProvider)));
