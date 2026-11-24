import { Router, type Response } from 'express';
import { created, handle, ok } from '../../core/http';
import { currentUserId, requireAuth } from '../auth/auth.middleware';
import type { FinanceReportsService } from './finance-reports.service';
import {
  AdjustBalanceBody,
  BudgetParams,
  CreateCategoryBody,
  CreateRateBody,
  CreateTransactionBody,
  CreateTransferBody,
  CreateWalletBody,
  IdParams,
  ListTransactionsQuery,
  MonthQuery,
  OverviewQuery,
  ReportQuery,
  SetBudgetBody,
  UpdateTransactionBody,
  UpdateWalletBody,
} from './finance.schemas';
import type { FinanceService } from './finance.service';

/** /v1/finance */
export function financeRoutes(finance: FinanceService, reports: FinanceReportsService): Router {
  const router = Router();
  router.use(requireAuth);
  const noContent = (res: Response) => res.status(204).end();

  // ── overview & reports ──
  router.get(
    '/overview',
    handle({ query: OverviewQuery }, async (req, res) => {
      ok(res, await reports.overview(currentUserId(req), req.valid.query.currency, req.locale));
    }),
  );
  router.get(
    '/reports',
    handle({ query: ReportQuery }, async (req, res) => {
      ok(res, await reports.report(currentUserId(req), req.valid.query, req.locale));
    }),
  );

  // ── wallets ──
  router.get(
    '/wallets',
    handle({}, async (req, res) => {
      ok(res, await finance.listWallets(currentUserId(req)));
    }),
  );
  router.post(
    '/wallets',
    handle({ body: CreateWalletBody }, async (req, res) => {
      created(res, await finance.createWallet(currentUserId(req), req.valid.body));
    }),
  );
  router.patch(
    '/wallets/:id',
    handle({ params: IdParams, body: UpdateWalletBody }, async (req, res) => {
      ok(res, await finance.updateWallet(currentUserId(req), req.valid.params.id, req.valid.body));
    }),
  );
  router.delete(
    '/wallets/:id',
    handle({ params: IdParams }, async (req, res) => {
      await finance.deleteWallet(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );
  router.post(
    '/wallets/:id/adjust',
    handle({ params: IdParams, body: AdjustBalanceBody }, async (req, res) => {
      const { balance, note } = req.valid.body;
      ok(res, await finance.adjustBalance(currentUserId(req), req.valid.params.id, balance, note));
    }),
  );

  // ── transactions ──
  router.get(
    '/transactions',
    handle({ query: ListTransactionsQuery }, async (req, res) => {
      ok(res, await finance.listTransactions(currentUserId(req), req.valid.query, req.locale));
    }),
  );
  router.post(
    '/transactions',
    handle({ body: CreateTransactionBody }, async (req, res) => {
      created(res, await finance.createTransaction(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.patch(
    '/transactions/:id',
    handle({ params: IdParams, body: UpdateTransactionBody }, async (req, res) => {
      ok(res, await finance.updateTransaction(currentUserId(req), req.valid.params.id, req.valid.body, req.locale));
    }),
  );
  router.delete(
    '/transactions/:id',
    handle({ params: IdParams }, async (req, res) => {
      await finance.deleteTransaction(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── transfers / currency exchange ──
  router.post(
    '/transfers',
    handle({ body: CreateTransferBody }, async (req, res) => {
      created(res, await finance.createTransfer(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.delete(
    '/transfers/:id',
    handle({ params: IdParams }, async (req, res) => {
      await finance.deleteTransfer(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── exchange rates ──
  router.get(
    '/rates',
    handle({}, async (req, res) => {
      ok(res, await finance.listRates(currentUserId(req)));
    }),
  );
  router.post(
    '/rates',
    handle({ body: CreateRateBody }, async (req, res) => {
      created(res, await finance.addRate(currentUserId(req), req.valid.body.rate, req.valid.body.effectiveAt));
    }),
  );
  router.delete(
    '/rates/:id',
    handle({ params: IdParams }, async (req, res) => {
      await finance.deleteRate(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── categories ──
  router.get(
    '/categories',
    handle({}, async (req, res) => {
      ok(res, await finance.listCategories(currentUserId(req), req.locale));
    }),
  );
  router.post(
    '/categories',
    handle({ body: CreateCategoryBody }, async (req, res) => {
      created(res, await finance.createCategory(currentUserId(req), req.valid.body, req.locale));
    }),
  );
  router.delete(
    '/categories/:id',
    handle({ params: IdParams }, async (req, res) => {
      await finance.deleteCategory(currentUserId(req), req.valid.params.id);
      noContent(res);
    }),
  );

  // ── budgets (Pro) ──
  router.get(
    '/budgets',
    handle({ query: MonthQuery }, async (req, res) => {
      ok(res, await reports.budgets(currentUserId(req), req.valid.query.month, req.locale));
    }),
  );
  router.put(
    '/budgets/:categoryId',
    handle({ params: BudgetParams, body: SetBudgetBody }, async (req, res) => {
      const { amount, currency } = req.valid.body;
      ok(res, await reports.setBudget(currentUserId(req), req.valid.params.categoryId, amount, currency, req.locale));
    }),
  );
  router.delete(
    '/budgets/:categoryId',
    handle({ params: BudgetParams }, async (req, res) => {
      await reports.deleteBudget(currentUserId(req), req.valid.params.categoryId);
      noContent(res);
    }),
  );

  return router;
}
