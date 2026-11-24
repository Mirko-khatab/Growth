/**
 * Syncs reference data from code into MySQL: plans & features, relapse reasons, quotes,
 * finance categories, the exercise library and the food library. Safe to run repeatedly (upserts by stable key).
 */
import { PrismaClient } from '@prisma/client';
import { newId } from '../core/ids';
import { DEFAULT_PLAN, FEATURE_KEYS, FEATURES, PLAN_IDS, PLAN_MATRIX } from '../entitlements/features';
import { FINANCE_CATEGORIES } from '../modules/finance/presets';
import { EXERCISES } from '../modules/gym/presets';
import { FOODS } from '../modules/nutrition/presets';
import { PRESET_REASONS } from '../modules/habits/presets';
import { QUOTES } from '../modules/motivation/quotes';

const prisma = new PrismaClient();

async function main() {
  for (const key of FEATURE_KEYS) {
    await prisma.feature.upsert({
      where: { key },
      create: { key, description: FEATURES[key].description },
      update: { description: FEATURES[key].description },
    });
  }

  for (const planId of PLAN_IDS) {
    const plan = PLAN_MATRIX[planId];
    await prisma.plan.upsert({
      where: { id: planId },
      create: { id: planId, name: plan.name, isDefault: planId === DEFAULT_PLAN },
      update: { name: plan.name, isDefault: planId === DEFAULT_PLAN },
    });
    for (const key of FEATURE_KEYS) {
      const grant = plan.grants[key];
      await prisma.planFeature.upsert({
        where: { planId_featureKey: { planId, featureKey: key } },
        create: { planId, featureKey: key, enabled: grant.enabled, limit: grant.limit },
        update: { enabled: grant.enabled, limit: grant.limit },
      });
    }
  }

  for (const [i, r] of PRESET_REASONS.entries()) {
    await prisma.relapseReason.upsert({
      where: { key: r.key },
      create: { id: newId(), key: r.key, labels: r.labels, icon: r.icon, sortOrder: i },
      update: { labels: r.labels, icon: r.icon, sortOrder: i },
    });
  }

  for (const q of QUOTES) {
    await prisma.motivationQuote.upsert({
      where: { id: q.id },
      create: { id: q.id, audience: q.audience, text: q.text },
      update: { audience: q.audience, text: q.text },
    });
  }

  for (const [i, c] of FINANCE_CATEGORIES.entries()) {
    await prisma.financeCategory.upsert({
      where: { key: c.key },
      create: { id: newId(), key: c.key, kind: c.kind, labels: c.labels, icon: c.icon, sortOrder: i },
      update: { kind: c.kind, labels: c.labels, icon: c.icon, sortOrder: i },
    });
  }

  for (const e of EXERCISES) {
    await prisma.exercise.upsert({
      where: { key: e.key },
      create: { id: newId(), key: e.key, labels: e.labels, muscle: e.muscle, metric: e.metric },
      update: { labels: e.labels, muscle: e.muscle, metric: e.metric },
    });
  }

  for (const f of FOODS) {
    const { key, labels, serving, ...macros } = f;
    await prisma.food.upsert({
      where: { key },
      create: { id: newId(), key, labels, serving, ...macros },
      update: { labels, serving, ...macros },
    });
  }

  console.log(
    `Seeded ${FEATURE_KEYS.length} features, ${PLAN_IDS.length} plans, ${PRESET_REASONS.length} relapse reasons, ` +
      `${QUOTES.length} quotes, ${FINANCE_CATEGORIES.length} finance categories, ${EXERCISES.length} exercises, ${FOODS.length} foods`,
  );
}

main()
  .catch((err) => {
    console.error(err);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
