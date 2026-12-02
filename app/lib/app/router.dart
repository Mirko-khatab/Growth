import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/domain/app_user.dart';
import '../features/billing/admin_payments_screen.dart';
import '../features/billing/paywall_screen.dart';
import '../core/ads/reward_gate.dart';
import '../core/design_system/design_system.dart';
import '../features/auth/presentation/account_gate.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/verify_email_screen.dart';
import '../features/finance/presentation/budgets_screen.dart';
import '../features/finance/presentation/finance_reports_screen.dart';
import '../features/finance/presentation/finance_screen.dart';
import '../features/finance/presentation/rates_screen.dart';
import '../features/finance/presentation/transactions_screen.dart';
import '../features/goals/presentation/goal_detail_screen.dart';
import '../features/goals/presentation/goal_editor_screen.dart';
import '../features/goals/presentation/goals_screen.dart';
import '../features/gym/presentation/exercise_history_screen.dart';
import '../features/gym/presentation/gym_screen.dart';
import '../features/gym/presentation/program_editor_screen.dart';
import '../features/gym/presentation/programs_screen.dart';
import '../features/gym/presentation/workout_screen.dart';
import '../features/habits/domain/habit.dart';
import '../features/habits/presentation/habit_detail_screen.dart';
import '../features/habits/presentation/habit_editor_screen.dart';
import '../features/habits/presentation/habits_screen.dart';
import '../features/journal/journal_screens.dart';
import '../features/medications/presentation/medications_screen.dart';
import '../features/planner/planner_screen.dart';
import '../features/reports/report_screens.dart';
import '../features/nutrition/presentation/meal_plan_screen.dart';
import '../features/nutrition/presentation/weight_screen.dart';
import '../features/reviews/review_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/shell/home_shell.dart';
import '../features/shell/splash_screen.dart';
import '../features/tasks/presentation/inbox_screen.dart';
import '../features/today/presentation/today_screen.dart';
import 'routes.dart';

/// Full-screen pages (detail, editors) are pushed on the root navigator, above the tab bar.
final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  // bridge Riverpod → Listenable so GoRouter re-runs redirect when auth changes
  final authState = ValueNotifier<AsyncValue<AppUser?>>(const AsyncLoading());
  ref
    ..onDispose(authState.dispose)
    ..listen(authControllerProvider, (_, next) => authState.value = next, fireImmediately: true);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.today,
    refreshListenable: authState,
    redirect: (context, state) {
      final auth = authState.value;
      final location = state.matchedLocation;

      if (auth.isLoading || auth.hasError) return location == Routes.splash ? null : Routes.splash;

      // No login wall: guests use the app straight away. Accounts must confirm their email first,
      // since an unreachable address makes the account unrecoverable.
      final user = auth.valueOrNull;
      if (user != null && !user.emailVerified) return location == Routes.verifyEmail ? null : Routes.verifyEmail;
      final leaving = location == Routes.splash || location == Routes.verifyEmail;
      if (user != null && (leaving || Routes.authRoutes.contains(location))) return Routes.today;
      if (user == null && leaving) return Routes.today;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, __) => const LoginScreen()),
      GoRoute(path: Routes.register, builder: (_, __) => const RegisterScreen()),
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, state) => ForgotPasswordScreen(initialEmail: state.extra as String?),
      ),
      GoRoute(path: Routes.verifyEmail, builder: (_, __) => const VerifyEmailScreen()),
      // full-screen pages outside the tab shell live on the root navigator by default
      GoRoute(
        path: Routes.goals,
        builder: (_, __) => const AccountGate(fullScreen: true, child: GoalsScreen()),
        routes: [
          GoRoute(path: 'new', builder: (_, __) => const GoalEditorScreen()),
          GoRoute(
            path: ':id',
            builder: (_, state) => GoalDetailScreen(goalId: state.pathParameters['id']!),
            routes: [
              GoRoute(path: 'edit', builder: (_, state) => GoalEditorScreen(goalId: state.pathParameters['id']))
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.journal,
        builder: (_, __) => const JournalHistoryScreen(),
        routes: [
          GoRoute(path: ':date', builder: (_, state) => JournalEditorScreen(date: state.pathParameters['date']!))
        ],
      ),
      GoRoute(path: Routes.inbox, builder: (_, __) => const InboxScreen()),
      GoRoute(
        path: Routes.medications,
        builder: (_, __) => const MedicationsScreen(),
        routes: [
          GoRoute(
            path: 'report',
            builder: (context, __) => AccountGate(
              fullScreen: true,
              message: context.l10n.accountRequiredReports,
              child: RewardGate(fullScreen: true, title: context.l10n.medReport, child: const MedicationReportScreen()),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.review,
        builder: (context, __) => AccountGate(
          fullScreen: true,
          message: context.l10n.accountRequiredReports,
          child: RewardGate(fullScreen: true, title: context.l10n.reviewTitle, child: const ReviewScreen()),
        ),
      ),
      GoRoute(path: Routes.paywall, builder: (_, __) => const AccountGate(fullScreen: true, child: PaywallScreen())),
      GoRoute(
        path: Routes.adminPayments,
        builder: (_, __) => const AccountGate(fullScreen: true, child: AdminPaymentsScreen()),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => HomeShell(shell: shell),
        branches: [
          // order must match ShellBranches
          StatefulShellBranch(routes: [GoRoute(path: Routes.today, builder: (_, __) => const TodayScreen())]),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.planner,
                builder: (_, __) => const PlannerScreen(),
                routes: [
                  GoRoute(
                    path: 'report',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, __) => AccountGate(
                      fullScreen: true,
                      message: context.l10n.accountRequiredReports,
                      child: RewardGate(fullScreen: true, title: context.l10n.plannerReport, child: const PlannerReportScreen()),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.habits,
                builder: (_, __) => const HabitsScreen(),
                routes: [
                  // 'new' must come before ':id' so it isn't captured as an id
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, state) => HabitEditorScreen(initialKind: state.extra as HabitKind?),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, state) => HabitDetailScreen(habitId: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: rootNavigatorKey,
                        builder: (_, state) => HabitEditorScreen(habitId: state.pathParameters['id']),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.finance,
                builder: (_, __) => const AccountGate(child: FinanceScreen()),
                routes: [
                  GoRoute(
                      path: 'transactions',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, __) => const TransactionsScreen()),
                  GoRoute(path: 'rates', parentNavigatorKey: rootNavigatorKey, builder: (_, __) => const RatesScreen()),
                  GoRoute(
                      path: 'reports',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, __) => const FinanceReportsScreen()),
                  GoRoute(
                      path: 'budgets', parentNavigatorKey: rootNavigatorKey, builder: (_, __) => const BudgetsScreen()),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.gym,
                builder: (_, __) => const AccountGate(child: GymScreen()),
                routes: [
                  GoRoute(
                    path: 'programs',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, __) => const ProgramsScreen(),
                    routes: [
                      GoRoute(
                          path: 'new',
                          parentNavigatorKey: rootNavigatorKey,
                          builder: (_, __) => const ProgramEditorScreen()),
                      GoRoute(
                        path: ':id',
                        parentNavigatorKey: rootNavigatorKey,
                        builder: (_, state) => ProgramEditorScreen(programId: state.pathParameters['id']),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'workout/:id',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, state) => WorkoutScreen(sessionId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                      path: 'nutrition/plan',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, __) => const MealPlanScreen()),
                  GoRoute(
                      path: 'nutrition/weight',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, __) => const WeightScreen()),
                  GoRoute(
                    path: 'exercises/:id',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, state) => ExerciseHistoryScreen(exerciseId: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(routes: [GoRoute(path: Routes.more, builder: (_, __) => const SettingsScreen())]),
        ],
      ),
    ],
  );
});
