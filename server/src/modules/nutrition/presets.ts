import type { Translations } from '../../core/locale';

type T = Required<Translations>;
type Preset = { key: string; labels: T; serving: T; kcal: number; proteinG: number; carbsG: number; fatG: number };

const t = (en: string, ar: string, ckb: string): T => ({ en, ar, ckb });

// common serving descriptions
const S = {
  piece: t('1 piece', 'قطعة واحدة', 'یەک دانە'),
  plate: t('1 plate', 'صحن واحد', 'یەک قاپ'),
  bowl: t('1 bowl', 'طاسة واحدة', 'یەک کاسە'),
  cup: t('1 cup', 'كوب واحد', 'یەک کوپ'),
  skewer: t('1 skewer', 'شيش واحد', 'یەک شیش'),
  sandwich: t('1 sandwich', 'لفة واحدة', 'یەک ساندویچ'),
  medium: t('1 medium', 'حبة متوسطة', 'یەک دانەی مامناوەند'),
  serving: t('1 serving', 'حصة واحدة', 'یەک بەش'),
  g: (n: number) => t(`${n} g`, `${n} غرام`, `${n} گرام`),
};

const food = (key: string, labels: T, serving: T, kcal: number, proteinG: number, carbsG: number, fatG: number): Preset => ({
  key,
  labels,
  serving,
  kcal,
  proteinG,
  carbsG,
  fatG,
});

/**
 * Everyday foods in Iraq and Kurdistan, per typical serving. Values are reasonable averages
 * (home cooking varies) — users can add their own foods for exact numbers.
 */
export const FOODS: Preset[] = [
  food('samoon', t('Samoon bread', 'صمون', 'سەمون'), t('1 samoon', 'صمونة واحدة', 'یەک سەمون'), 270, 9, 55, 1.5),
  food('flatbread', t('Flatbread', 'خبز', 'نان'), t('1 loaf', 'رغيف واحد', 'یەک نان'), 190, 6, 38, 1),
  food('rice', t('Rice', 'تمن', 'برنج'), t('1 cup cooked', 'كوب مطبوخ', 'یەک کوپی کوڵاو'), 205, 4.3, 45, 0.4),
  food('biryani', t('Biryani', 'برياني', 'بریانی'), S.plate, 600, 22, 75, 22),
  food('quzi', t('Quzi', 'قوزي', 'قوزی'), S.plate, 750, 38, 70, 35),
  food('dolma', t('Dolma', 'دولمة', 'دۆڵمە'), S.piece, 60, 1.5, 8, 2.5),
  food('kubba', t('Kubba', 'كبة', 'کوبە'), S.piece, 180, 8, 15, 10),
  food('kebab', t('Kebab', 'كباب', 'کەباب'), S.skewer, 290, 18, 2, 23),
  food('tikka', t('Chicken tikka', 'تكة دجاج', 'تکەی مریشک'), S.skewer, 180, 25, 2, 8),
  food('chicken_breast', t('Chicken breast', 'صدر دجاج', 'سنگی مریشک'), S.g(100), 165, 31, 0, 3.6),
  food('shawarma', t('Chicken shawarma', 'شاورما دجاج', 'شاوەرمەی مریشک'), S.sandwich, 500, 30, 45, 22),
  food('falafel', t('Falafel sandwich', 'لفة فلافل', 'ساندویچی فەلافل'), S.sandwich, 450, 14, 55, 20),
  food('lentil_soup', t('Lentil soup', 'شوربة عدس', 'شۆربای نیسک'), S.bowl, 230, 13, 35, 4),
  food('hummus', t('Hummus', 'حمص', 'حومس'), t('2 tbsp', 'ملعقتان كبيرتان', 'دوو کەوچکی گەورە'), 75, 2.4, 4, 5),
  food('salad', t('Salad', 'سلطة', 'زەڵاتە'), S.bowl, 120, 2, 12, 7),
  food('fries', t('French fries', 'بطاطا مقلية', 'پەتاتەی سوورکراو'), S.serving, 365, 4, 48, 17),
  food('egg', t('Egg', 'بيضة', 'هێلکە'), t('1 egg', 'بيضة واحدة', 'یەک هێلکە'), 78, 6.3, 0.6, 5.3),
  food('laban', t('Laban drink', 'لبن', 'دۆ'), S.cup, 150, 8, 11, 8),
  food('yogurt', t('Yogurt', 'لبن رائب', 'ماست'), S.g(150), 90, 5, 7, 5),
  food('white_cheese', t('White cheese', 'جبن أبيض', 'پەنیری سپی'), S.g(30), 80, 5, 1, 6.5),
  food('milk', t('Milk', 'حليب', 'شیر'), S.cup, 150, 8, 12, 8),
  food('oats', t('Oats', 'شوفان', 'شۆفان'), S.g(40), 150, 5, 27, 2.5),
  food('tuna', t('Tuna', 'تونة', 'تونە'), t('1 can', 'علبة واحدة', 'یەک قوتوو'), 130, 28, 0, 1),
  food('whey', t('Whey protein', 'بروتين واي', 'پرۆتینی وەی'), t('1 scoop', 'سكوب واحد', 'یەک سکوپ'), 120, 24, 3, 1.5),
  food('dates', t('Dates', 'تمر', 'خورما'), t('3 dates', '3 تمرات', '3 دانە خورما'), 70, 0.6, 19, 0),
  food('banana', t('Banana', 'موز', 'مۆز'), S.medium, 105, 1.3, 27, 0.4),
  food('apple', t('Apple', 'تفاح', 'سێو'), S.medium, 95, 0.5, 25, 0.3),
  food('orange', t('Orange', 'برتقال', 'پرتەقاڵ'), S.medium, 62, 1.2, 15, 0.2),
  food('tea', t('Tea with sugar', 'شاي بالسكر', 'چای بە شەکرەوە'), t('1 istikan', 'استكان واحد', 'یەک ئیستیکان'), 35, 0, 9, 0),
];
