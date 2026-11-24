import type { Translations } from '../../core/locale';

/** App-wide relapse reasons. Users can add their own on top. `key` is stable forever. */
export const PRESET_REASONS: { key: string; icon: string; labels: Required<Translations> }[] = [
  { key: 'boredom', icon: 'boredom', labels: { en: 'Boredom', ar: 'الملل', ckb: 'بێزاری' } },
  { key: 'stress', icon: 'stress', labels: { en: 'Stress', ar: 'التوتر', ckb: 'فشاری دەروونی' } },
  { key: 'anxiety', icon: 'anxiety', labels: { en: 'Anxiety', ar: 'القلق', ckb: 'دڵەڕاوکێ' } },
  { key: 'loneliness', icon: 'loneliness', labels: { en: 'Loneliness', ar: 'الوحدة', ckb: 'تەنیایی' } },
  { key: 'sadness', icon: 'sadness', labels: { en: 'Sadness', ar: 'الحزن', ckb: 'خەمباری' } },
  { key: 'tired', icon: 'tired', labels: { en: 'Tiredness', ar: 'التعب', ckb: 'ماندوویی' } },
  { key: 'cant_sleep', icon: 'cant_sleep', labels: { en: "Couldn't sleep", ar: 'الأرق', ckb: 'بێخەوی' } },
  { key: 'notification', icon: 'notification', labels: { en: 'A notification', ar: 'إشعار', ckb: 'ئاگادارکردنەوە' } },
  { key: 'social', icon: 'social', labels: { en: 'Social pressure', ar: 'ضغط الأصدقاء', ckb: 'فشاری هاوڕێیان' } },
  { key: 'autopilot', icon: 'autopilot', labels: { en: 'On autopilot', ar: 'عادة تلقائية', ckb: 'بێئاگایی' } },
  { key: 'reward', icon: 'reward', labels: { en: 'Treating myself', ar: 'مكافأة نفسي', ckb: 'خەڵاتکردنی خۆم' } },
  { key: 'other', icon: 'other', labels: { en: 'Other', ar: 'أخرى', ckb: 'هی تر' } },
];
