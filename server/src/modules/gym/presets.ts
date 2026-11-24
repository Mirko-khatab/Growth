import type { Translations } from '../../core/locale';

type Muscle = 'chest' | 'back' | 'shoulders' | 'legs' | 'arms' | 'core' | 'full_body' | 'cardio';
type Metric = 'weight_reps' | 'reps' | 'duration';
type Preset = { key: string; muscle: Muscle; metric: Metric; labels: Required<Translations> };

const ex = (key: string, muscle: Muscle, metric: Metric, en: string, ar: string, ckb: string): Preset => ({
  key,
  muscle,
  metric,
  labels: { en, ar, ckb },
});

/**
 * Exercise library. Arabic / Kurdish names use the terms people actually say in Iraqi gyms
 * (mostly loanwords), so they match what a coach writes on the plan.
 */
export const EXERCISES: Preset[] = [
  ex('bench_press', 'chest', 'weight_reps', 'Bench press', 'بنش برس', 'بێنچ پرێس'),
  ex('incline_db_press', 'chest', 'weight_reps', 'Incline dumbbell press', 'بنش مائل دمبل', 'ئینکلاین دەمبڵ پرێس'),
  ex('chest_fly', 'chest', 'weight_reps', 'Chest fly', 'تفتيح صدر', 'فلای سنگ'),
  ex('push_up', 'chest', 'reps', 'Push-up', 'ضغط', 'پوش ئەپ'),
  ex('dips', 'chest', 'reps', 'Dips', 'متوازي', 'دیپس'),
  ex('deadlift', 'back', 'weight_reps', 'Deadlift', 'ديدلفت', 'دێدلیفت'),
  ex('pull_up', 'back', 'reps', 'Pull-up', 'عقلة', 'پوڵ ئەپ'),
  ex('lat_pulldown', 'back', 'weight_reps', 'Lat pulldown', 'سحب أمامي', 'لات پوڵداون'),
  ex('barbell_row', 'back', 'weight_reps', 'Barbell row', 'تجديف بار', 'ڕۆی بار'),
  ex('seated_row', 'back', 'weight_reps', 'Seated cable row', 'سحب أرضي', 'ڕۆی دانیشتوو'),
  ex('overhead_press', 'shoulders', 'weight_reps', 'Overhead press', 'ضغط أكتاف', 'شۆڵدەر پرێس'),
  ex('lateral_raise', 'shoulders', 'weight_reps', 'Lateral raise', 'رفرفة جانبي', 'لاتەراڵ ڕەیز'),
  ex('face_pull', 'shoulders', 'weight_reps', 'Face pull', 'فيس بول', 'فەیس پوڵ'),
  ex('squat', 'legs', 'weight_reps', 'Back squat', 'سكوات', 'سکوات'),
  ex('leg_press', 'legs', 'weight_reps', 'Leg press', 'ضغط أرجل', 'لێگ پرێس'),
  ex('romanian_deadlift', 'legs', 'weight_reps', 'Romanian deadlift', 'رومانيان ديدلفت', 'ڕۆمانیان دێدلیفت'),
  ex('leg_extension', 'legs', 'weight_reps', 'Leg extension', 'رفرفة أمامي', 'لێگ ئێکستێنشن'),
  ex('leg_curl', 'legs', 'weight_reps', 'Leg curl', 'رفرفة خلفي', 'لێگ کێرڵ'),
  ex('lunge', 'legs', 'weight_reps', 'Lunge', 'طعنات', 'لەنج'),
  ex('hip_thrust', 'legs', 'weight_reps', 'Hip thrust', 'هيب ثرست', 'هیپ سراست'),
  ex('calf_raise', 'legs', 'weight_reps', 'Calf raise', 'سمانة', 'کاڵف ڕەیز'),
  ex('barbell_curl', 'arms', 'weight_reps', 'Barbell curl', 'بايسبس بار', 'بایسێپس بار'),
  ex('hammer_curl', 'arms', 'weight_reps', 'Hammer curl', 'هامر', 'هامەر کێرڵ'),
  ex('triceps_pushdown', 'arms', 'weight_reps', 'Triceps pushdown', 'ترايسبس كيبل', 'ترایسێپس پوشداون'),
  ex('skull_crusher', 'arms', 'weight_reps', 'Skull crusher', 'ترايسبس فرنسي', 'سکەڵ کرەشەر'),
  ex('plank', 'core', 'duration', 'Plank', 'بلانك', 'پلانک'),
  ex('crunch', 'core', 'reps', 'Crunch', 'بطن', 'کرانچ'),
  ex('hanging_leg_raise', 'core', 'reps', 'Hanging leg raise', 'رفع أرجل معلق', 'بەرزکردنەوەی قاچ بە هەڵواسراوی'),
  ex('treadmill', 'cardio', 'duration', 'Treadmill', 'جهاز المشي', 'ترێدمیل'),
  ex('cycling', 'cardio', 'duration', 'Cycling', 'دراجة', 'پاسکیل'),
  ex('jump_rope', 'cardio', 'duration', 'Jump rope', 'حبل القفز', 'گوریس بازدان'),
];
