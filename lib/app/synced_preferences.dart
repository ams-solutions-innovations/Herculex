import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/sync/preferences/synced_preferences_bridge.dart';
import 'package:herculex/data/sync/preferences/syncing_shared_preferences.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/nutrition/application/goals_providers.dart';
import 'package:herculex/features/nutrition/application/meal_slots_provider.dart';
import 'package:herculex/features/nutrition/application/nutrient_settings_provider.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/workouts/application/merged_exercises_provider.dart';
import 'package:herculex/features/workouts/application/own_one_rep_max_provider.dart';
import 'package:herculex/features/workouts/application/performance_hint_mode_provider.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/data/merged_exercises.dart';
import 'package:herculex/features/workouts/data/own_one_rep_max.dart';
import 'package:herculex/features/workouts/data/workout_quick_action_settings.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_settings_sheet.dart';

/// Which SharedPreferences keys follow the account to every device (web
/// track W3). Everything else stays on the device that set it.
///
/// Deliberately *not* synced: `theme_mode` (light/dark is per screen), the
/// dashboard layout, the workout sounds and volume (the speaker is the
/// phone's), notification and widget settings, per-device consents,
/// the XP ledger (to become a synced table in Phase 24), Labs data (device
/// only by design), and `assistance_*` keys — those embed a local exercise id
/// that means a different exercise on another device.
abstract final class SyncedPreferenceKeys {
  static const exact = <String>{
    LocalProfileRepository.prefsKey,
    'nutrition_meal_slots_v1',
    'nutrition_visible_nutrients_v1',
    'nutrition_micronutrients_visible_v1',
    UnitsNotifier.prefsKey,
    'app_color_theme',
    AppDesignNotifier.prefsKey,
    CalmMotionNotifier.prefsKey,
    ShowDrawingsNotifier.prefsKey,
    RestTimerEnabledNotifier.prefsKey,
    DefaultRestTimerNotifier.prefsKey,
    PerformanceHintModeNotifier.prefsKey,
    QuickLoadStepNotifier.prefsKey,
    'supplements_config_v1',
    SleepGoalController.prefsKey,
    ClockFormatNotifier.prefsKey,
    rpeEnabledPrefsKey,
    supersetAutoScrollPrefsKey,
    restBetweenSetsPrefsKey,
    restBetweenExercisesPrefsKey,
    livePrAlertPrefsKey,
    FirstWeekdayNotifier.prefsKey,
  };

  static const prefixes = <String>[
    'goals_',
    'diet_',
    'min_targets_',
    'meal_',
    'supplements_taken_',
    OwnOneRepMaxes.prefix,
    MergedExercises.prefix,
  ];

  static bool isSynced(String key) =>
      exact.contains(key) || prefixes.any(key.startsWith);
}

/// Providers that read synced keys when they are built. When the cloud
/// changes a key they are rebuilt so the screen shows the new value.
final List<ProviderOrFamily> _preferenceReaders = [
  mealSlotsProvider,
  activeDietPlanProvider,
  startingWeightProvider,
  goalWeightProvider,
  weeklyGoalProvider,
  fitnessGoalsProvider,
  showNetCarbsByMealProvider,
  mealGoalsProvider,
  minimumTargetsProvider,
  visibleNutrientIdsProvider,
  micronutrientsVisibleProvider,
  unitsProvider,
  appColorThemeProvider,
  calmMotionProvider,
  showDrawingsProvider,
  restTimerEnabledProvider,
  defaultRestTimerProvider,
  performanceHintModeProvider,
  ownOneRepMaxesProvider,
  mergedExercisesProvider,
  quickLoadStepProvider,
  supplementRepositoryProvider,
  sleepTargetHoursProvider,
  clockFormatProvider,
  rpeEnabledProvider,
  supersetAutoScrollProvider,
  restBetweenSetsProvider,
  restBetweenExercisesProvider,
  livePrAlertProvider,
  firstWeekdayProvider,
];

/// The [SyncedPreferencesBridge] that mirrors the account's synced keys, and
/// refreshes the affected providers when a pull changes one. Null where
/// preferences aren't wrapped (widget tests use plain SharedPreferences).
///
/// It does nothing until the account session coordinator attaches it, after
/// the phone has been claimed (and a previous account wiped), and seeds it
/// after the account's first pull. Nothing else may: a bridge attached early
/// would upload the previous account's preferences into the new one.
final syncedPreferencesBridgeProvider = Provider<SyncedPreferencesBridge?>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  if (prefs is! SyncingSharedPreferences) return null;

  final bridge = SyncedPreferencesBridge(
    db: ref.watch(appDatabaseProvider),
    prefs: prefs,
    isSynced: SyncedPreferenceKeys.isSynced,
    onRemoteChange: (keys) {
      if (keys.contains(LocalProfileRepository.prefsKey)) {
        ref.read(localProfileRepositoryProvider).reloadFromStorage();
      }
      if (keys.contains(AppDesignNotifier.prefsKey)) {
        ref.invalidate(appDesignProvider);
      }
      for (final reader in _preferenceReaders) {
        ref.invalidate(reader);
      }
    },
  );
  ref.onDispose(bridge.dispose);

  return bridge;
});
