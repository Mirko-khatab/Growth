import type { Prisma, TransactionType } from '@prisma/client';
import { db, type Db } from '../../core/db';
import { FX_BASE, FX_QUOTE } from './finance.domain';

export interface TransactionFilter {
  walletId?: string;
  categoryId?: string;
  type?: TransactionType;
  from?: Date;
  to?: Date;
}

/** Keyset pagination: newest first, ties broken by id. */
export interface Cursor {
  occurredAt: Date;
  id: string;
}

const withCategory = { category: true } as const;

export function createFinanceRepository(prisma: Db = db) {
  const live = (userId: string) => ({ userId, deletedAt: null });

  return {
    // ─────────── wallets ───────────
    listWallets: (userId: string, archived: boolean) =>
      prisma.wallet.findMany({
        where: { ...live(userId), archivedAt: archived ? { not: null } : null },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      }),

    findWallet: (userId: string, id: string) => prisma.wallet.findFirst({ where: { ...live(userId), id } }),

    countActiveWallets: (userId: string) => prisma.wallet.count({ where: { ...live(userId), archivedAt: null } }),

    walletCurrencies: async (userId: string): Promise<string[]> =>
      (await prisma.wallet.findMany({ where: live(userId), distinct: ['currency'], select: { currency: true } })).map(
        (w) => w.currency,
      ),

    createWallet: (data: Prisma.WalletUncheckedCreateInput) => prisma.wallet.create({ data }),

    updateWallet: (id: string, data: Prisma.WalletUncheckedUpdateInput) => prisma.wallet.update({ where: { id }, data }),

    /** Removes the wallet and its own transactions in one DB transaction. */
    softDeleteWallet: async (id: string): Promise<void> => {
      const now = new Date();
      await prisma.$transaction([
        prisma.transaction.updateMany({ where: { walletId: id, deletedAt: null }, data: { deletedAt: now } }),
        prisma.wallet.update({ where: { id }, data: { deletedAt: now } }),
      ]);
    },

    /** balance = initial + Σ signed amounts — one GROUP BY for any number of wallets. */
    sumsByWallet: async (walletIds: string[]): Promise<Map<string, bigint>> => {
      if (!walletIds.length) return new Map();
      const rows = await prisma.transaction.groupBy({
        by: ['walletId'],
        where: { walletId: { in: walletIds }, deletedAt: null },
        _sum: { amountMinor: true },
      });
      return new Map(rows.map((r) => [r.walletId, r._sum.amountMinor ?? 0n]));
    },

    // ─────────── transactions ───────────
    listTransactions: (userId: string, f: TransactionFilter, cursor: Cursor | null, limit: number) =>
      prisma.transaction.findMany({
        where: {
          ...live(userId),
          ...(f.walletId && { walletId: f.walletId }),
          ...(f.categoryId && { categoryId: f.categoryId }),
          ...(f.type && { type: f.type }),
          ...((f.from || f.to) && { date: { ...(f.from && { gte: f.from }), ...(f.to && { lte: f.to }) } }),
          ...(cursor && {
            OR: [{ occurredAt: { lt: cursor.occurredAt } }, { occurredAt: cursor.occurredAt, id: { lt: cursor.id } }],
          }),
        },
        orderBy: [{ occurredAt: 'desc' }, { id: 'desc' }],
        take: limit + 1, // one extra tells us whether there is a next page
        include: withCategory,
      }),

    findTransaction: (userId: string, id: string) =>
      prisma.transaction.findFirst({ where: { ...live(userId), id }, include: withCategory }),

    createTransaction: (data: Prisma.TransactionUncheckedCreateInput) =>
      prisma.transaction.create({ data, include: withCategory }),

    updateTransaction: (id: string, data: Prisma.TransactionUncheckedUpdateInput) =>
      prisma.transaction.update({ where: { id }, data, include: withCategory }),

    softDeleteTransaction: async (id: string): Promise<void> => {
      await prisma.transaction.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    /** Both legs (+ the exchange rate it implies) commit together or not at all. */
    createTransfer: async (
      legs: [Prisma.TransactionUncheckedCreateInput, Prisma.TransactionUncheckedCreateInput],
      rate: Prisma.ExchangeRateUncheckedCreateInput | null,
    ) => {
      const [out, into] = await prisma.$transaction([
        prisma.transaction.create({ data: legs[0], include: withCategory }),
        prisma.transaction.create({ data: legs[1], include: withCategory }),
        ...(rate ? [prisma.exchangeRate.create({ data: rate })] : []),
      ]);
      return [out, into] as const;
    },

    softDeleteTransfer: async (userId: string, transferId: string): Promise<number> =>
      (await prisma.transaction.updateMany({ where: { ...live(userId), transferId }, data: { deletedAt: new Date() } })).count,

    // ─────────── exchange rates (canonical USD/IQD) ───────────
    /** The rate in force at `at`; falls back to the earliest later one for back-dated entries. */
    rateAt: async (userId: string, at: Date) =>
      (await prisma.exchangeRate.findFirst({
        where: { userId, base: FX_BASE, quote: FX_QUOTE, effectiveAt: { lte: at } },
        orderBy: { effectiveAt: 'desc' },
      })) ??
      prisma.exchangeRate.findFirst({
        where: { userId, base: FX_BASE, quote: FX_QUOTE },
        orderBy: { effectiveAt: 'asc' },
      }),

    listRates: (userId: string, limit: number) =>
      prisma.exchangeRate.findMany({
        where: { userId, base: FX_BASE, quote: FX_QUOTE },
        orderBy: { effectiveAt: 'desc' },
        take: limit,
      }),

    createRate: (data: Prisma.ExchangeRateUncheckedCreateInput) => prisma.exchangeRate.create({ data }),

    deleteRate: async (userId: string, id: string): Promise<number> =>
      (await prisma.exchangeRate.deleteMany({ where: { userId, id } })).count,

    // ─────────── categories ───────────
    listCategories: (userId: string) =>
      prisma.financeCategory.findMany({
        where: { deletedAt: null, OR: [{ userId: null }, { userId }] },
        orderBy: [{ kind: 'asc' }, { sortOrder: 'asc' }, { createdAt: 'asc' }],
      }),

    findCategory: (userId: string, id: string) =>
      prisma.financeCategory.findFirst({ where: { id, deletedAt: null, OR: [{ userId: null }, { userId }] } }),

    createCategory: (data: Prisma.FinanceCategoryUncheckedCreateInput) => prisma.financeCategory.create({ data }),

    softDeleteCategory: async (id: string): Promise<void> => {
      await prisma.financeCategory.update({ where: { id }, data: { deletedAt: new Date() } });
    },

    // ─────────── budgets ───────────
    listBudgets: (userId: string) => prisma.budget.findMany({ where: { userId }, include: { category: true } }),

    upsertBudget: (data: { id: string; userId: string; categoryId: string; amountMinor: bigint; currency: string }) =>
      prisma.budget.upsert({
        where: { userId_categoryId: { userId: data.userId, categoryId: data.categoryId } },
        create: data,
        update: { amountMinor: data.amountMinor, currency: data.currency },
        include: { category: true },
      }),

    deleteBudget: async (userId: string, categoryId: string): Promise<void> => {
      await prisma.budget.deleteMany({ where: { userId, categoryId } });
    },

    // ─────────── reports ───────────
    /**
     * Income/expense summed per (day, type, category, currency, rate snapshot).
     * The DB does the heavy lifting; the result size is bounded by days × categories × rates.
     */
    amountGroups: (userId: string, from: Date, to: Date) =>
      prisma.transaction.groupBy({
        by: ['date', 'type', 'categoryId', 'currency', 'fxBase', 'fxQuote', 'fxRate'],
        where: { ...live(userId), type: { in: ['income', 'expense'] }, date: { gte: from, lte: to } },
        _sum: { amountMinor: true },
      }),
  };
}

export type FinanceRepository = ReturnType<typeof createFinanceRepository>;
