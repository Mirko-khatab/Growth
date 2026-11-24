import type { Translations } from '../../core/locale';

type Preset = { key: string; kind: 'income' | 'expense'; icon: string; labels: Required<Translations> };

/** App-wide finance categories. `key` is stable forever; users can add their own. */
export const FINANCE_CATEGORIES: Preset[] = [
  { key: 'food', kind: 'expense', icon: 'food', labels: { en: 'Food & dining', ar: 'طعام ومطاعم', ckb: 'خواردن و چێشتخانە' } },
  { key: 'groceries', kind: 'expense', icon: 'groceries', labels: { en: 'Groceries', ar: 'مواد غذائية', ckb: 'خواردەمەنی ماڵ' } },
  { key: 'transport', kind: 'expense', icon: 'transport', labels: { en: 'Transport', ar: 'مواصلات', ckb: 'گواستنەوە' } },
  { key: 'fuel', kind: 'expense', icon: 'fuel', labels: { en: 'Fuel', ar: 'وقود', ckb: 'سووتەمەنی' } },
  { key: 'bills', kind: 'expense', icon: 'bills', labels: { en: 'Bills & utilities', ar: 'فواتير وخدمات', ckb: 'پسوولە و خزمەتگوزاری' } },
  { key: 'rent', kind: 'expense', icon: 'rent', labels: { en: 'Rent & housing', ar: 'إيجار وسكن', ckb: 'کرێ و نیشتەجێبوون' } },
  { key: 'phone', kind: 'expense', icon: 'phone', labels: { en: 'Phone & internet', ar: 'هاتف وإنترنت', ckb: 'مۆبایل و ئینتەرنێت' } },
  { key: 'shopping', kind: 'expense', icon: 'shopping', labels: { en: 'Shopping', ar: 'تسوق', ckb: 'بازاڕکردن' } },
  { key: 'health', kind: 'expense', icon: 'health', labels: { en: 'Health', ar: 'صحة', ckb: 'تەندروستی' } },
  { key: 'gym', kind: 'expense', icon: 'gym', labels: { en: 'Gym & sport', ar: 'نادي ورياضة', ckb: 'یانە و وەرزش' } },
  { key: 'education', kind: 'expense', icon: 'education', labels: { en: 'Education', ar: 'تعليم', ckb: 'خوێندن' } },
  { key: 'entertainment', kind: 'expense', icon: 'entertainment', labels: { en: 'Entertainment', ar: 'ترفيه', ckb: 'کات بەسەربردن' } },
  { key: 'family', kind: 'expense', icon: 'family', labels: { en: 'Family', ar: 'عائلة', ckb: 'خێزان' } },
  { key: 'gifts', kind: 'expense', icon: 'gifts', labels: { en: 'Gifts & charity', ar: 'هدايا وصدقات', ckb: 'دیاری و خێر' } },
  { key: 'personal', kind: 'expense', icon: 'personal', labels: { en: 'Personal care', ar: 'عناية شخصية', ckb: 'چاودێری کەسی' } },
  { key: 'travel', kind: 'expense', icon: 'travel', labels: { en: 'Travel', ar: 'سفر', ckb: 'گەشت' } },
  { key: 'other_expense', kind: 'expense', icon: 'other', labels: { en: 'Other', ar: 'أخرى', ckb: 'هی تر' } },
  { key: 'salary', kind: 'income', icon: 'salary', labels: { en: 'Salary', ar: 'راتب', ckb: 'مووچە' } },
  { key: 'freelance', kind: 'income', icon: 'freelance', labels: { en: 'Freelance', ar: 'عمل حر', ckb: 'کاری ئازاد' } },
  { key: 'business', kind: 'income', icon: 'business', labels: { en: 'Business', ar: 'تجارة', ckb: 'بازرگانی' } },
  { key: 'bonus', kind: 'income', icon: 'bonus', labels: { en: 'Bonus', ar: 'مكافأة', ckb: 'پاداشت' } },
  { key: 'gift_income', kind: 'income', icon: 'gifts', labels: { en: 'Gifts received', ar: 'هدايا مستلمة', ckb: 'دیاری وەرگیراو' } },
  { key: 'refund', kind: 'income', icon: 'refund', labels: { en: 'Refund', ar: 'استرداد', ckb: 'گەڕاندنەوەی پارە' } },
  { key: 'other_income', kind: 'income', icon: 'other', labels: { en: 'Other income', ar: 'دخل آخر', ckb: 'داهاتی تر' } },
];
