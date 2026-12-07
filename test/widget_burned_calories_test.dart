import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_database.dart';

/// The home-screen widget must show the same budget as the app, whether or not
/// "Include Burned Calories" is on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.ams.herculex/widget');

  late AppDatabase db;
  Map<Object?, Object?>? sent;

  setUp(() async {
    db = await openTestDatabase();
    sent = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'syncNutrition') {
            sent = call.arguments as Map<Object?, Object?>;
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await db.close();
  });

  Future<(Map<Object?, Object?>, RemainingCalories)> syncAndRead({
    required bool countBurned,
  }) async {
    SharedPreferences.setMockInitialValues({
      LocalProfileRepository.prefsKey: Profile(
        goal: FitnessGoal.maintenance,
        activityLevel: ActivityLevel.active,
        ageYears: 30,
        weightKg: 80,
        heightCm: 180,
        sex: BiologicalSex.male,
        countBurnedCalories: countBurned,
      ).encode(),
    });
    final prefs = await SharedPreferences.getInstance();
    await db
        .into(db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(
            dateIso: dateIso(DateTime.now()),
            kind: 'active_kcal',
            value: 300,
          ),
        );

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);
    final app = container.listen(remainingCaloriesProvider, (_, _) {});
    container.listen(widgetMacroSyncControllerProvider, (_, _) {});
    await Future<void>.delayed(const Duration(seconds: 1));

    return (sent!, app.read()!);
  }

  test('setting off: burned calories are not added to the widget', () async {
    final (widget, app) = await syncAndRead(countBurned: false);

    expect(widget['exerciseKcal'], 0);
    expect(widget['baseGoalKcal'], app.goal);
    expect(widget['remainingKcal'], app.remaining);
  });

  test('setting on: the widget counts them as the app does', () async {
    final (widget, app) = await syncAndRead(countBurned: true);

    expect(widget['exerciseKcal'], 300);
    expect(widget['baseGoalKcal'], app.goal);
    expect(widget['remainingKcal'], app.remaining);
  });
}
