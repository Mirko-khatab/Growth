import type { Prisma, Transaction, Wallet } from '@prisma/client';
import { decodeCursor, encodeCursor } from '../../core/cursor';
import { localDateOf, localToDbDate } from '../../core/dates';
import { AppError } from '../../core/errors';
import { newId } from '../../core/ids';
import type { Locale } from '../../core/locale';
import { convertWithPair, rateFromAmounts, toMinor, type Currency, type FxPair } from '../../core/money';
import type { EntitlementsService } from '../../entitlements/entitlements.service';
import { assertFeature, assertWithinLimit } from '../../entitlements/resolve';
import type { UsersRepository } from '../users/users.repository';
import { FX_BASE, FX_QUOTE } from './finance.domain';
import {
  pairOf,
  snapshotColumns,
  toCategoryDto,
  toRateDto,
  toTransactionDto,
  toWalletDto,
} from './finance.dto';
import type { FinanceRepository } from './finance.repository';
import type {
  CreateTransactionInput,
  CreateTransferInput,
  CreateWalletInput,
  ListTransactionsInput,
  UpdateTransactionInput,
  UpdateWalletInput,
} from './finance.schemas';

const bad = (path: string, message: string) => AppError.badRequest([{ path, message }]);

export function createFinanceService(deps: {
  repo: FinanceRepository;
  users: UsersRepository;
  entitlements: EntitlementsService;
  now?: () => Date;
}) {
  const { repo, users, entitlements, now = () => new Date() } = deps;

  // ─────────── helpers ───────────

  async function requireWallet(userId: string, id: string, path = 'walletId'): Promise<Wallet> {
    const wallet = await repo.findWallet(userId, id);
    if (!wallet) throw AppError.notFound(path);
    return wallet;
  }

  async function requireTransaction(userId: string, id: string) {
    const tx = await repo.findTransaction(userId, id);
    if (!tx) throw AppError.notFound('transaction');
    return tx;
  }

  /** Category must exist, belong to the user (or be a preset) and match income/expense. */
  async function checkCategory(userId: string, categoryId: string | null | undefined, kind: 'income' | 'expense') {
    if (!categoryId) return;
    const category = await repo.findCategory(userId, categoryId);
    if (!category) throw AppError.notFound('category');
    if (category.kind !== kind) throw bad('categoryId', `Category is for ${category.kind}, not ${kind}`);
  }

  async function rateAt(userId: string, at: Date): Promise<FxPair | null> {
    return pairOf(await repo.rateAt(userId, at));
  }

  async function balanceOf(wallet: Wallet): Promise<bigint> {
    return wallet.initialBalanceMinor + ((await repo.sumsByWallet([wallet.id])).get(wallet.id) ?? 0n);
  }

  /** Amount + date + FX snapshot columns for a transaction happening at `at`. */
  async function timing(userId: string, at: Date) {
    const { timezone } = await users.settings(userId);
    return { occurredAt: at, date: localToDbDate(localDateOf(at, timezone)), ...snapshotColumns(await rateAt(userId, at)) };
  }

  function minor(amount: string, currency: string, path = 'amount'): bigint {
    try {
      return toMinor(amount, currency as Currency);
    } catch (e) {
      throw bad(path, (e as Error).message);
    }
  }

  return {
    // ─────────── wallets ───────────

    async listWallets(userId: string, archived = false) {
      const wallets = await repo.listWallets(userId, archived);
      const sums = await repo.sumsByWallet(wallets.map((w) => w.id));
      return wallets.map((w) => toWalletDto(w, w.initialBalanceMinor + (sums.get(w.id) ?? 0n)));
    },

    async createWallet(userId: string, input: CreateWalletInput) {
      const [{ entitlements: ent }, count, currencies] = await Promise.all([
        entitlements.forUser(userId),
        repo.countActiveWallets(userId),
        repo.walletCurrencies(userId),
      ]);
      assertWithinLimit(ent, 'finance.wallets.max', count);
      if (currencies.some((c) => c !== input.currency)) assertFeature(ent, 'finance.multi_currency');

      const initial = minor(input.initialBalance, input.currency, 'initialBalance');
      const wallet = await repo.createWallet({
        id: input.id ?? newId(),
        userId,
        name: input.name,
        currency: input.currency,
        type: input.type,
        icon: input.icon,
        color: input.color,
        sortOrder: input.sortOrder ?? 0,
        initialBalanceMinor: initial,
      });
      return toWalletDto(wallet, initial);
    },

    async updateWallet(userId: string, id: string, input: UpdateWalletInput) {
      const wallet = await requireWallet(userId, id, 'wallet');
      const { archived, ...rest } = input;
      const updated = await repo.updateWallet(id, {
        ...rest,
        ...(archived !== undefined && { archivedAt: archived ? (wallet.archivedAt ?? now()) : null }),
      });
      return toWalletDto(updated, await balanceOf(updated));
    },

    async deleteWallet(userId: string, id: string) {
      await requireWallet(userId, id, 'wallet');
      await repo.softDeleteWallet(id);
    },

    /** "My cash is actually 245,000" → records the difference as an adjustment. */
    async adjustBalance(userId: string, id: string, balance: string, note: string | undefined) {
      const wallet = await requireWallet(userId, id, 'wallet');
      const delta = minor(balance, wallet.currency, 'balance') - (await balanceOf(wallet));
      if (delta !== 0n) {
        await repo.createTransaction({
          id: newId(),
          userId,
          walletId: id,
          type: 'adjustment',
          amountMinor: delta,
          currency: wallet.currency,
          note: note ?? null,
          ...(await timing(userId, now())),
        });
      }
      return { wallet: toWalletDto(wallet, await balanceOf(wallet)), adjustedBy: { amountMinor: delta, currency: wallet.currency } };
    },

    // ─────────── transactions ───────────

    async listTransactions(userId: string, q: ListTransactionsInput, locale: Locale) {
      const cursor = q.cursor ? decodeCursor(q.cursor) : null;
      if (q.cursor && !cursor) throw bad('cursor', 'Invalid cursor');
      const rows = await repo.listTransactions(
        userId,
        {
          walletId: q.walletId,
          categoryId: q.categoryId,
          type: q.type,
          from: q.from ? localToDbDate(q.from) : undefined,
          to: q.to ? localToDbDate(q.to) : undefined,
        },
        cursor && { occurredAt: cursor.at, id: cursor.id },
        q.limit,
      );
      const page = rows.slice(0, q.limit);
      return {
        items: page.map((t) => toTransactionDto(t, locale)),
        nextCursor: rows.length > q.limit ? encodeCursor(page.at(-1)!.occurredAt, page.at(-1)!.id) : null,
      };
    },

    async createTransaction(userId: string, input: CreateTransactionInput, locale: Locale) {
      const wallet = await requireWallet(userId, input.walletId);
      await checkCategory(userId, input.categoryId, input.type);
      const amount = minor(input.amount, wallet.currency);
      const tx = await repo.createTransaction({
        id: input.id ?? newId(),
        userId,
        walletId: wallet.id,
        type: input.type,
        amountMinor: input.type === 'expense' ? -amount : amount,
        currency: wallet.currency,
        categoryId: input.categoryId ?? null,
        note: input.note ?? null,
        ...(await timing(userId, input.occurredAt ?? now())),
      });
      return toTransactionDto(tx, locale);
    },

    async updateTransaction(userId: string, id: string, input: UpdateTransactionInput, locale: Locale) {
      const tx = await requireTransaction(userId, id);
      const onlyNote = Object.keys(input).every((k) => k === 'note');
      if ((tx.type === 'transfer' || tx.type === 'adjustment') && !onlyNote) {
        throw bad('type', 'Only the note of a transfer or adjustment can be edited; delete and re-create it instead');
      }

      const type = input.type ?? (tx.type as 'income' | 'expense');
      const wallet = input.walletId ? await requireWallet(userId, input.walletId) : null;
      const currency = wallet?.currency ?? tx.currency;
      const categoryId = input.categoryId !== undefined ? input.categoryId : tx.categoryId;
      await checkCategory(userId, categoryId, type);

      // re-derive the signed amount whenever any of its inputs changed
      const magnitude =
        input.amount !== undefined ? minor(input.amount, currency) : tx.amountMinor < 0n ? -tx.amountMinor : tx.amountMinor;
      if (wallet && wallet.currency !== tx.currency && input.amount === undefined) {
        throw bad('amount', 'Moving to a wallet in another currency needs the amount in that currency');
      }

      const data: Prisma.TransactionUncheckedUpdateInput = {
        ...(input.note !== undefined && { note: input.note }),
        ...(!onlyNote && {
          type,
          walletId: wallet?.id ?? tx.walletId,
          currency,
          categoryId,
          amountMinor: type === 'expense' ? -magnitude : magnitude,
        }),
        ...(input.occurredAt && (await timing(userId, input.occurredAt))),
      };
      return toTransactionDto(await repo.updateTransaction(id, data), locale);
    },

    async deleteTransaction(userId: string, id: string) {
      const tx: Transaction = await requireTransaction(userId, id);
      if (tx.transferId) await repo.softDeleteTransfer(userId, tx.transferId);
      else await repo.softDeleteTransaction(id);
    },

    // ─────────── transfers & currency exchange ───────────

    /**
     * Moves money between wallets. Across currencies this *is* a currency exchange:
     * the rate you actually got is derived from the two amounts and saved to your rate history.
     */
    async createTransfer(userId: string, input: CreateTransferInput, locale: Locale) {
      const [from, to] = await Promise.all([
        requireWallet(userId, input.fromWalletId, 'fromWalletId'),
        requireWallet(userId, input.toWalletId, 'toWalletId'),
      ]);
      const at = input.occurredAt ?? now();
      const sent = { amountMinor: minor(input.amount, from.currency), currency: from.currency as Currency };
      const sameCurrency = from.currency === to.currency;

      let received = sent;
      let pair = await rateAt(userId, at);
      let derivedRate: string | null = null;

      if (!sameCurrency) {
        if (input.receivedAmount) {
          received = { amountMinor: minor(input.receivedAmount, to.currency, 'receivedAmount'), currency: to.currency as Currency };
          const [base, quote] = from.currency === FX_BASE ? [sent, received] : [received, sent];
          derivedRate = rateFromAmounts(base, quote);
          pair = { base: FX_BASE, quote: FX_QUOTE, rate: derivedRate };
        } else if (pair) {
          received = convertWithPair(sent, to.currency as Currency, pair);
        } else {
          throw bad('receivedAmount', 'Enter the amount received (no exchange rate on file yet)');
        }
      }

      const { timezone } = await users.settings(userId);
      const transferId = input.id ?? newId();
      const shared = {
        userId,
        type: 'transfer' as const,
        transferId,
        note: input.note ?? null,
        occurredAt: at,
        date: localToDbDate(localDateOf(at, timezone)),
        ...snapshotColumns(pair),
      };
      const [out, into] = await repo.createTransfer(
        [
          { ...shared, id: newId(), walletId: from.id, amountMinor: -sent.amountMinor, currency: from.currency },
          { ...shared, id: newId(), walletId: to.id, amountMinor: received.amountMinor, currency: to.currency },
        ],
        derivedRate
          ? { id: newId(), userId, base: FX_BASE, quote: FX_QUOTE, rate: derivedRate, effectiveAt: at, source: 'exchange' }
          : null,
      );
      return { transferId, legs: [toTransactionDto(out, locale), toTransactionDto(into, locale)], rate: derivedRate };
    },

    async deleteTransfer(userId: string, transferId: string) {
      if ((await repo.softDeleteTransfer(userId, transferId)) === 0) throw AppError.notFound('transfer');
    },

    // ─────────── exchange rates ───────────

    async listRates(userId: string) {
      return (await repo.listRates(userId, 100)).map(toRateDto);
    },

    async addRate(userId: string, rate: string, effectiveAt: Date | undefined) {
      const row = await repo.createRate({
        id: newId(),
        userId,
        base: FX_BASE,
        quote: FX_QUOTE,
        rate,
        effectiveAt: effectiveAt ?? now(),
        source: 'manual',
      });
      return toRateDto(row);
    },

    async deleteRate(userId: string, id: string) {
      if ((await repo.deleteRate(userId, id)) === 0) throw AppError.notFound('rate');
    },

    // ─────────── categories ───────────

    async listCategories(userId: string, locale: Locale) {
      return (await repo.listCategories(userId)).map((c) => toCategoryDto(c, locale));
    },

    async createCategory(userId: string, input: { id?: string; kind: 'income' | 'expense'; name: string; icon: string }, locale: Locale) {
      const row = await repo.createCategory({ id: input.id ?? newId(), userId, kind: input.kind, name: input.name, icon: input.icon, sortOrder: 1000 });
      return toCategoryDto(row, locale);
    },

    async deleteCategory(userId: string, id: string) {
      const category = await repo.findCategory(userId, id);
      if (!category || category.userId !== userId) throw AppError.notFound('category'); // presets stay
      await repo.softDeleteCategory(id);
    },
  };
}

export type FinanceService = ReturnType<typeof createFinanceService>;
