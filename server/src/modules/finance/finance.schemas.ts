import { z } from 'zod';
import { LocalDateSchema, rangeQuery } from '../../core/dates';
import { IdSchema } from '../../core/ids';
import { SUPPORTED_CURRENCIES } from '../../core/money';

/** Positive decimal string, e.g. "12.50" — converted to minor units against the wallet's currency. */
export const AmountSchema = z.string().trim().regex(/^\d{1,13}(\.\d{1,2})?$/, 'Expected a positive amount');
/** Signed variant for balances. */
export const SignedAmountSchema = z.string().trim().regex(/^-?\d{1,13}(\.\d{1,2})?$/, 'Expected an amount');
const Currency = z.enum(SUPPORTED_CURRENCIES);
const Color = z.string().regex(/^#[0-9A-Fa-f]{6}$/);

// ── wallets ──
const WalletFields = z.object({
  name: z.string().trim().min(1).max(80),
  type: z.enum(['cash', 'bank', 'card', 'savings', 'other']).default('cash'),
  icon: z.string().max(48).default('wallet'),
  color: Color.default('#46BEBC'),
  sortOrder: z.number().int().min(0).optional(),
});

export const CreateWalletBody = WalletFields.extend({
  id: IdSchema.optional(),
  currency: Currency,
  initialBalance: SignedAmountSchema.default('0'),
});

// currency is fixed: a wallet's history only makes sense in one currency
export const UpdateWalletBody = WalletFields.partial().extend({ archived: z.boolean().optional() });

export const AdjustBalanceBody = z.object({ balance: SignedAmountSchema, note: z.string().trim().max(500).optional() });

// ── transactions ──
export const CreateTransactionBody = z.object({
  id: IdSchema.optional(),
  walletId: IdSchema,
  type: z.enum(['income', 'expense']),
  amount: AmountSchema,
  categoryId: IdSchema.nullable().optional(),
  note: z.string().trim().max(500).nullable().optional(),
  occurredAt: z.coerce.date().optional(),
});

export const UpdateTransactionBody = CreateTransactionBody.omit({ id: true }).partial();

export const ListTransactionsQuery = z.object({
  walletId: IdSchema.optional(),
  categoryId: IdSchema.optional(),
  type: z.enum(['income', 'expense', 'transfer', 'adjustment']).optional(),
  from: LocalDateSchema.optional(),
  to: LocalDateSchema.optional(),
  /** opaque cursor from the previous page */
  cursor: z.string().max(200).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(30),
});

export const CreateTransferBody = z
  .object({
    id: IdSchema.optional(),
    fromWalletId: IdSchema,
    toWalletId: IdSchema,
    amount: AmountSchema,
    /** what arrived in the destination wallet; required when currencies differ unless a rate is on file */
    receivedAmount: AmountSchema.optional(),
    note: z.string().trim().max(500).nullable().optional(),
    occurredAt: z.coerce.date().optional(),
  })
  .refine((t) => t.fromWalletId !== t.toWalletId, { message: 'Choose two different wallets', path: ['toWalletId'] });

// ── rates, categories, budgets, reports ──
export const CreateRateBody = z.object({
  /** 1 USD = rate IQD */
  rate: z.string().trim().regex(/^\d{1,12}(\.\d{1,8})?$/).refine((r) => Number(r) > 0, 'Rate must be positive'),
  effectiveAt: z.coerce.date().optional(),
});

export const CreateCategoryBody = z.object({
  id: IdSchema.optional(),
  kind: z.enum(['income', 'expense']),
  name: z.string().trim().min(1).max(60),
  icon: z.string().max(48).default('other'),
});

export const BudgetParams = z.object({ categoryId: IdSchema });
/** `currency` defaults to the user's reporting currency. */
export const SetBudgetBody = z.object({ amount: AmountSchema, currency: Currency.optional() });
export const MonthQuery = z.object({ month: z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/, 'Expected YYYY-MM') });

const DisplayCurrency = z.object({ currency: Currency.optional() });
export const OverviewQuery = DisplayCurrency;
export const ReportQuery = rangeQuery(366).and(
  DisplayCurrency.extend({ valuation: z.enum(['historical', 'current']).default('historical') }),
);

export const IdParams = z.object({ id: IdSchema });

export type CreateWalletInput = z.infer<typeof CreateWalletBody>;
export type UpdateWalletInput = z.infer<typeof UpdateWalletBody>;
export type CreateTransactionInput = z.infer<typeof CreateTransactionBody>;
export type UpdateTransactionInput = z.infer<typeof UpdateTransactionBody>;
export type ListTransactionsInput = z.infer<typeof ListTransactionsQuery>;
export type CreateTransferInput = z.infer<typeof CreateTransferBody>;
