import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/settings/presentation/account_settings_view.dart';
import 'package:herculex/features/settings/presentation/appearance_settings_view.dart';
import 'package:herculex/features/settings/presentation/calendar_settings_view.dart';
import 'package:herculex/features/settings/presentation/data_library_settings_view.dart';
import 'package:herculex/features/settings/presentation/permissions_settings_view.dart';
import 'package:herculex/features/settings/presentation/preferences_settings_view.dart';
import 'package:herculex/features/watch/presentation/views/my_watch_view.dart';
import 'package:herculex/features/workouts/presentation/views/workout_settings_view.dart';

/// The pages one tap from Settings.
List<RouteBase> settingsRoutes() => [
  GoRoute(
    path: AppRoutes.settingsAppearance,
    builder: (_, _) => const AppearanceSettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsPermissions,
    builder: (_, _) => const PermissionsSettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsPreferences,
    builder: (_, _) => const PreferencesSettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsWorkouts,
    builder: (_, _) => const WorkoutSettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsData,
    builder: (_, _) => const DataLibrarySettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsAccount,
    builder: (_, _) => const AccountSettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsCalendar,
    builder: (_, _) => const CalendarSettingsView(),
  ),
  GoRoute(
    path: AppRoutes.settingsWatch,
    builder: (_, _) => const MyWatchView(),
  ),
];
