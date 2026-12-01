import cors from 'cors';
import express, { type Express } from 'express';
import helmet from 'helmet';
import { pinoHttp } from 'pino-http';
import { env } from './config/env';
import { errorHandler, notFoundHandler, ok } from './core/http';
import { localeMiddleware } from './core/locale';
import { logger } from './core/logger';
import { createEntitlementsService, type EntitlementsService } from './entitlements/entitlements.service';
import { createAuthRepository } from './modules/auth/auth.repository';
import { authRoutes } from './modules/auth/auth.routes';
import { createAuthService, type AuthService } from './modules/auth/auth.service';
import { createSocialVerifier } from './modules/auth/social';
import { createBillingRepository } from './modules/billing/billing.repository';
import { adminRoutes, billingRoutes } from './modules/billing/billing.routes';
import { createBillingService, type BillingService } from './modules/billing/billing.service';
import { createExportService, exportRoutes, type ExportService } from './modules/export/export.module';
import { createFinanceReportsService, type FinanceReportsService } from './modules/finance/finance-reports.service';
import { createFinanceRepository } from './modules/finance/finance.repository';
import { financeRoutes } from './modules/finance/finance.routes';
import { createFinanceService, type FinanceService } from './modules/finance/finance.service';
import { createNutritionRepository } from './modules/nutrition/nutrition.repository';
import { nutritionRoutes } from './modules/nutrition/nutrition.routes';
import { createNutritionService, type NutritionService } from './modules/nutrition/nutrition.service';
import { createGymRepository } from './modules/gym/gym.repository';
import { gymRoutes } from './modules/gym/gym.routes';
import { createGymService, type GymService } from './modules/gym/gym.service';
import { createGoalsRepository } from './modules/goals/goals.repository';
import { goalsRoutes } from './modules/goals/goals.routes';
import { createGoalsService, type GoalsService } from './modules/goals/goals.service';
import { createHabitsRepository } from './modules/habits/habits.repository';
import { habitsRoutes, relapseReasonsRoutes } from './modules/habits/habits.routes';
import { createHabitsService, type HabitsService } from './modules/habits/habits.service';
import { createJournalService, journalRoutes, type JournalService } from './modules/journal/journal.module';
import { motivationRoutes } from './modules/motivation/motivation.routes';
import {
  createMedicationReportService,
  createReportsService,
  reportsRoutes,
  type MedicationReportService,
  type ReportsService,
} from './modules/reports/reports.routes';
import { reviewsRoutes } from './modules/reviews/reviews.routes';
import { createReviewsService, type ReviewsService } from './modules/reviews/reviews.service';
import { syncRoutes } from './modules/sync/sync.routes';
import { createSyncService, type SyncService } from './modules/sync/sync.service';
import { createTasksRepository } from './modules/tasks/tasks.repository';
import { tasksRoutes } from './modules/tasks/tasks.routes';
import { createTasksService, type TasksService } from './modules/tasks/tasks.service';
import { meRoutes } from './modules/users/me.routes';
import { createUsersRepository } from './modules/users/users.repository';

// BigInt (money minor units) → JSON string, so no precision is lost on the wire
(BigInt.prototype as unknown as { toJSON: () => string }).toJSON = function (this: bigint) {
  return this.toString();
};

export interface AppDeps {
  auth: AuthService;
  entitlements: EntitlementsService;
  habits: HabitsService;
  reports: ReportsService;
  medicationReports: MedicationReportService;
  goals: GoalsService;
  tasks: TasksService;
  journal: JournalService;
  finance: FinanceService;
  financeReports: FinanceReportsService;
  gym: GymService;
  nutrition: NutritionService;
  reviews: ReviewsService;
  exporter: ExportService;
  billing: BillingService;
  sync: SyncService;
}

/** Composition root: the one place concrete repositories are wired into services. */
export function defaultDeps(): AppDeps {
  const users = createUsersRepository();
  const habitsRepo = createHabitsRepository();
  const financeRepo = createFinanceRepository();
  const entitlements = createEntitlementsService();

  const goals = createGoalsService({ repo: createGoalsRepository(), users, entitlements });
  const habits = createHabitsService({ repo: habitsRepo, users, entitlements });
  const tasks = createTasksService({ repo: createTasksRepository(), users, entitlements, goals });
  const journal = createJournalService();
  const financeReports = createFinanceReportsService({ repo: financeRepo, users, entitlements });
  const gym = createGymService({ repo: createGymRepository(), users, entitlements });
  const nutrition = createNutritionService({ repo: createNutritionRepository(), entitlements });

  return {
    auth: createAuthService({ repo: createAuthRepository(), social: createSocialVerifier() }),
    entitlements,
    habits,
    reports: createReportsService({ habits: habitsRepo, users }),
    medicationReports: createMedicationReportService({ users }),
    goals,
    tasks,
    journal,
    finance: createFinanceService({ repo: financeRepo, users, entitlements }),
    financeReports,
    gym,
    nutrition,
    // cross-module views are composed from the module services, never from their repositories
    reviews: createReviewsService({ users, habits, tasks, financeReports, gym, nutrition, journal }),
    exporter: createExportService(),
    billing: createBillingService({ repo: createBillingRepository() }),
    sync: createSyncService({ goals }),
  };
}

/** Tests pass only the services they fake; everything else uses the real wiring (Prisma connects lazily). */
export function createApp(overrides: Partial<AppDeps> = {}): Express {
  const deps: AppDeps = { ...defaultDeps(), ...overrides };
  const app = express();

  app.disable('x-powered-by');
  app.set('trust proxy', 1);
  app.use(helmet());
  app.use(cors({ origin: env.CORS_ORIGINS === '*' ? true : env.CORS_ORIGINS.split(',') }));
  // a first sync uploads everything a guest created on the phone
  app.use('/v1/sync', express.json({ limit: '8mb' }));
  app.use(express.json({ limit: '1mb' }));
  app.use(pinoHttp({ logger, autoLogging: { ignore: (req) => req.url === '/health' } }));
  app.use(localeMiddleware);

  app.get('/health', (_req, res) => ok(res, { status: 'ok' }));

  const v1 = express.Router();
  v1.use('/auth', authRoutes(deps.auth));
  v1.use('/me', meRoutes(deps.entitlements));
  v1.use('/habits', habitsRoutes(deps.habits));
  v1.use('/relapse-reasons', relapseReasonsRoutes(deps.habits));
  v1.use('/reports', reportsRoutes(deps.reports, deps.entitlements, deps.medicationReports));
  v1.use('/motivation', motivationRoutes());
  v1.use('/tasks', tasksRoutes(deps.tasks));
  v1.use('/goals', goalsRoutes(deps.goals));
  v1.use('/journal', journalRoutes(deps.journal));
  v1.use('/finance', financeRoutes(deps.finance, deps.financeReports));
  v1.use('/gym', gymRoutes(deps.gym));
  v1.use('/nutrition', nutritionRoutes(deps.nutrition));
  v1.use('/export', exportRoutes(deps.exporter, deps.entitlements));
  v1.use('/billing', billingRoutes(deps.billing));
  v1.use('/sync', syncRoutes(deps.sync));
  v1.use('/admin', adminRoutes(deps.billing));
  v1.use(reviewsRoutes(deps.reviews)); // /dashboard, /reviews
  app.use('/v1', v1);

  app.use(notFoundHandler);
  app.use(errorHandler);
  return app;
}
