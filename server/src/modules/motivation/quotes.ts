import type { Translations } from '../../core/locale';

export type QuoteAudience = 'any' | 'build' | 'quit';

/** Seeded into motivation_quotes. Ids are stable so the seed can upsert. */
export const QUOTES: { id: number; audience: QuoteAudience; text: Required<Translations> }[] = [
  {
    id: 1,
    audience: 'any',
    text: {
      en: 'Small steps every day add up to big change.',
      ar: 'الخطوات الصغيرة كل يوم تصنع تغييراً كبيراً.',
      ckb: 'هەنگاوی بچووک هەموو ڕۆژێک گۆڕانکاریی گەورە دروست دەکات.',
    },
  },
  {
    id: 2,
    audience: 'any',
    text: {
      en: "You don't have to be perfect, just consistent.",
      ar: 'لا يجب أن تكون مثالياً، يكفي أن تكون مستمراً.',
      ckb: 'پێویست ناکات تەواو بیت، تەنها بەردەوام بە.',
    },
  },
  {
    id: 3,
    audience: 'build',
    text: {
      en: 'Show up today. Future you is watching.',
      ar: 'احضر اليوم. أنت في المستقبل يراقبك.',
      ckb: 'ئەمڕۆ ئامادە بە. خودی داهاتووت سەیرت دەکات.',
    },
  },
  {
    id: 4,
    audience: 'build',
    text: {
      en: "Don't break the chain — just one more day.",
      ar: 'لا تقطع السلسلة — يوم آخر فقط.',
      ckb: 'زنجیرەکە مەپچڕێنە — تەنها ڕۆژێکی تر.',
    },
  },
  {
    id: 5,
    audience: 'quit',
    text: {
      en: 'The urge will pass. You will still be here, stronger.',
      ar: 'الرغبة ستزول، وستبقى أنت هنا أقوى.',
      ckb: 'ئارەزووەکە تێدەپەڕێت، تۆ دەمێنیتەوە و بەهێزتر دەبیت.',
    },
  },
  {
    id: 6,
    audience: 'quit',
    text: {
      en: 'Every clean day is a vote for the person you want to be.',
      ar: 'كل يوم نظيف هو صوت للشخص الذي تريد أن تكونه.',
      ckb: 'هەر ڕۆژێکی پاک دەنگێکە بۆ ئەو کەسەی دەتەوێت ببیت.',
    },
  },
  {
    id: 7,
    audience: 'quit',
    text: {
      en: 'A slip is not a fall. Log it, learn from it, keep going.',
      ar: 'الزلّة ليست سقوطاً. سجّلها وتعلّم منها واستمر.',
      ckb: 'هەڵەیەک بە مانای شکست نییە. تۆماری بکە، لێیەوە فێر ببە و بەردەوام بە.',
    },
  },
  {
    id: 8,
    audience: 'any',
    text: {
      en: 'Discipline is choosing what you want most over what you want now.',
      ar: 'الانضباط هو اختيار ما تريده أكثر بدلاً مما تريده الآن.',
      ckb: 'دیسیپلین هەڵبژاردنی ئەوەیە کە زۆرترت دەوێت، نەک ئەوەی ئێستا دەتەوێت.',
    },
  },
  {
    id: 9,
    audience: 'quit',
    text: {
      en: 'Put the phone down. The night is for rest, not scrolling.',
      ar: 'ضع الهاتف جانباً. الليل للراحة لا للتصفح.',
      ckb: 'مۆبایلەکە دابنێ. شەو بۆ پشوودانە، نەک سکڕۆڵکردن.',
    },
  },
  {
    id: 10,
    audience: 'build',
    text: {
      en: 'Motivation gets you started. Habit keeps you going.',
      ar: 'الحماس يبدأ الطريق، والعادة تكمله.',
      ckb: 'هاندان دەستت پێدەکات، خوو بەردەوامت دەکات.',
    },
  },
  {
    id: 11,
    audience: 'any',
    text: {
      en: "Be proud of how far you've come.",
      ar: 'كن فخوراً بالمسافة التي قطعتها.',
      ckb: 'شانازی بەو ڕێگایە بکە کە بڕیوتە.',
    },
  },
  {
    id: 12,
    audience: 'any',
    text: {
      en: 'One day, or day one. You decide.',
      ar: 'يوماً ما، أو اليوم الأول. القرار لك.',
      ckb: 'ڕۆژێک لە ڕۆژان، یان ڕۆژی یەکەم. بڕیار بە دەستی خۆتە.',
    },
  },
];
