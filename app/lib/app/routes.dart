/// Route paths in one place — never hard-code a path string in a screen.
abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const verifyEmail = '/verify-email';

  static const today = '/today';
  static const planner = '/planner';
  static const plannerReport = '/planner/report';
  static const medications = '/medications';
  static const medicationReport = '/medications/report';
  static const habits = '/habits';
  static const finance = '/finance';
  static const gym = '/gym';
  static const more = '/more';

  /// pass a HabitKind as `extra` to preselect build / quit
  static const habitNew = '/habits/new';
  static String habitDetail(String id) => '/habits/$id';
  static String habitEdit(String id) => '/habits/$id/edit';

  static const goals = '/goals';
  static const goalNew = '/goals/new';
  static String goalDetail(String id) => '/goals/$id';
  static String goalEdit(String id) => '/goals/$id/edit';

  static const journal = '/journal';
  static String journalDay(String date) => '/journal/$date';

  static const inbox = '/inbox';
  static const review = '/review';

  static const paywall = '/pro';
  static const adminPayments = '/admin/payments';

  static const financeTransactions = '/finance/transactions';
  static const financeRates = '/finance/rates';
  static const financeReports = '/finance/reports';
  static const financeBudgets = '/finance/budgets';

  static const gymPrograms = '/gym/programs';
  static const gymProgramNew = '/gym/programs/new';
  static String gymProgramEdit(String id) => '/gym/programs/$id';
  static String gymWorkout(String sessionId) => '/gym/workout/$sessionId';
  static String gymExercise(String exerciseId) => '/gym/exercises/$exerciseId';

  static const nutritionPlan = '/gym/nutrition/plan';
  static const nutritionWeight = '/gym/nutrition/weight';

  /// sign-in pages: a signed-in user is sent on from these
  static const authRoutes = {login, register, forgotPassword};
}

/// Order of the tab branches in the router's StatefulShellRoute (the nav bar shows a subset).
abstract final class ShellBranches {
  static const today = 0;
  static const planner = 1;
  static const habits = 2;
  static const finance = 3;
  static const gym = 4;
  static const me = 5;
}
