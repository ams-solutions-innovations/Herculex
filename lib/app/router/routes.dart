/// Every route path in the app, in one place.
///
/// Navigation used to spell paths as string literals at each of ~74 call
/// sites, which is how `main_scaffold` silently drifted out of sync with
/// the route table and started landing users on `AppErrorScreen`: it pushed
/// `/profile/dream-physique` against a route registered as
/// `/dream-physique`.
///
/// Both `GoRoute(path: ...)` and every `context.go`/`context.push` now read
/// from here, so a typo is a compile error rather than a runtime error
/// screen. Parameterised routes get a builder function instead of a bare
/// constant — that is what stops a caller from hand-assembling
/// `'/exercise/$id'` and getting the separator wrong.
library;

/// Route paths as registered with GoRouter.
///
/// Nested paths are spelled in full here (GoRouter is configured with a flat
/// route list, so the registered path and the navigable path are the same
/// string).
abstract final class AppRoutes {
  // Shell
  static const root = '/';
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const app = '/app';

  /// Web build only: where phone-only routes are redirected.
  static const notOnWeb = '/not-on-web';

  // Web account flow (the phone has no sign-in gate).
  static const signIn = '/sign-in';

  /// The phone's sign-in page, opened from inside the app (Settings, the
  /// profile) or landed on after signing out. Not the web's [signIn] gate.
  static const accountSignIn = '/account/sign-in';
  static const resetPassword = '/reset-password';
  static const restoring = '/restoring';

  /// The question a sign-in asks when the phone holds data that is not that
  /// account's.
  static const accountDataChoice = '/account/data';

  // Workouts
  static const workoutHistory = '/workout-history/:id';
  static const plannedWorkoutPreview = '/planned-workout-preview/:id';
  static const exercise = '/exercise/:id';
  static const exercises = '/exercises';

  /// What a drop set, myo reps and every other set type is. `?type=<id>`
  /// highlights one technique.
  static const setTypesGuide = '/training-techniques';
  static const microWorkouts = '/micro-workouts';
  static const gyms = '/gyms';

  // Body / measurements
  static const measurements = '/measurements';
  static const measurementDetail = '/measurements/:metric';

  // Fasting
  static const fasting = '/fasting';
  static const fastingSchedule = '/fasting/schedule';
  static const fastingHistory = '/fasting/history';

  // Analytics
  static const insights = '/insights';
  static const insightsStory = '/insights/story';
  static const insightsTrends = '/insights/trends';
  static const labs = '/labs';
  static const herculInsights = '/labs/insights';
  static const cns = '/cns';
  static const recovery = '/recovery';
  static const personalRecords = '/personal-records';
  static const supplements = '/supplements';
  static const muscleVolume = '/muscle-volume';
  static const muscleVolumeDetail = '/muscle-volume/:muscle';
  static const weeklyReports = '/weekly-reports';
  static const weeklyReport = '/weekly-report/:isoYear/:isoWeek';

  // Importing workouts from other apps (Hevy CSV)
  static const workoutImport = '/workout-import';
  static const workoutScan = '/workout-scan';

  // A workout that already happened, typed in by hand
  static const logWorkout = '/log-workout';

  // The month view behind the Home calendar card
  static const workoutCalendar = '/workout-calendar';

  // Health
  static const health = '/health';
  static const steps = '/steps';
  static const sleep = '/sleep';
  static const sleepWindDown = '/sleep/wind-down';
  static const cycle = '/cycle';
  static const healthSamsung = '/health/samsung';
  static const healthApple = '/health/apple';
  static const healthGoogle = '/health/google';

  // Profile
  static const profile = '/profile';
  static const trainingLevel = '/training-level';
  static const levelSystem = '/training-level/how-it-works';
  static const notifications = '/notifications';
  static const settings = '/settings';
  static const settingsAppearance = '/settings/appearance';
  static const settingsPermissions = '/settings/permissions';
  static const settingsPreferences = '/settings/preferences';
  static const settingsWorkouts = '/settings/workouts';
  static const settingsData = '/settings/data';
  static const settingsAccount = '/settings/account';
  static const settingsCalendar = '/settings/calendar';
  static const settingsWatch = '/settings/watch';
  static const dreamPhysique = '/dream-physique';
  static const dreamPhysiquePriorities = '/dream-physique/priorities';
  static const dreamPhysiqueHistory = '/dream-physique/history';
  static const dreamPhysiqueProgress = '/dream-physique/progress';
  static const dreamPhysiqueRoadmap = '/dream-physique/roadmap';

  // Nutrition
  static const customFoods = '/custom-foods';
  static const customRecipes = '/custom-recipes';
  static const nutritionTargets = '/nutrition-targets';
  static const nutritionMealSlots = '/nutrition-meal-slots';
  static const nutritionNutrients = '/nutrition-nutrients';
  static const nutrientOverview = '/nutrient-overview';
  static const nutritionWeeklyStats = '/nutrition/weekly-stats';
  static const macroTrends = '/macro-trends/:macro';
  static const goals = '/goals';
  static const activityCalibration = '/activity-calibration';
  static const calorieMacroGoals = '/calorie-macro-goals';
  static const calorieMealGoals = '/calorie-meal-goals';

  // Programs
  static const rotationPools = '/rotation-pools';

  // Buddy
  static const gymBuddy = '/gym-buddy';
  static const buddyJoin = '/buddy/join';

  // Admin / diagnostics
  static const admin = '/admin';
  static const adminRecipe = '/admin/recipe';
  static const adminWorkout = '/admin/workout';
  static const diagnosticsErrors = '/diagnostics/errors';
}

/// Concrete paths for the parameterised routes.
///
/// Kept apart from [AppRoutes] because those constants carry GoRouter's
/// `:param` placeholders and are only ever correct in a `GoRoute(path:)`.
/// Passing one to `context.push` would navigate to the literal `:id`.
abstract final class AppPaths {
  static const _signedOutParam = 'signed-out';

  /// [AppRoutes.accountSignIn]; [signedOut] marks arriving by signing out,
  /// where there is no page to go back to.
  static String accountSignIn({bool signedOut = false}) => signedOut
      ? Uri(
          path: AppRoutes.accountSignIn,
          queryParameters: {_signedOutParam: '1'},
        ).toString()
      : AppRoutes.accountSignIn;

  /// Whether [uri] came from [accountSignIn] with `signedOut: true`.
  static bool isSignedOutArrival(Uri uri) =>
      uri.queryParameters[_signedOutParam] == '1';

  static String workoutHistory(int id) => '/workout-history/$id';
  static String plannedWorkoutPreview(int id) => '/planned-workout-preview/$id';
  static String exercise(int id) => '/exercise/$id';
  static String measurementDetail(String metric) => '/measurements/$metric';

  /// Muscle names carry spaces ("Front Delts"); GoRouter decodes them back.
  static String muscleVolumeDetail(String muscle) =>
      '/muscle-volume/${Uri.encodeComponent(muscle)}';
  static String macroTrends(String macro) => '/macro-trends/$macro';

  /// The trends page opened on one measure.
  static String insightsTrends(String trend) => Uri(
    path: AppRoutes.insightsTrends,
    queryParameters: {'trend': trend},
  ).toString();
  static String weeklyReport(int isoYear, int isoWeek) =>
      '/weekly-report/$isoYear/$isoWeek';
  static String notOnWeb(String from) =>
      Uri(path: AppRoutes.notOnWeb, queryParameters: {'from': from}).toString();
  static String dreamPhysiqueProgress({int? goalId}) => goalId == null
      ? AppRoutes.dreamPhysiqueProgress
      : '${AppRoutes.dreamPhysiqueProgress}?goalId=$goalId';
  static String dreamPhysiqueRoadmap({required int goalId}) =>
      '${AppRoutes.dreamPhysiqueRoadmap}?goalId=$goalId';
}
