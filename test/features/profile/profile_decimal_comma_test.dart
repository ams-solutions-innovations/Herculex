import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Measurements extends Fake implements MeasurementsRepository {
  @override
  Stream<List<BodyMeasurementData>> watchAll() => Stream.value(const []);

  @override
  Future<void> syncOnStartup() async {}

  @override
  Future<void> logMeasurement({
    required String dateIso,
    required String metric,
    required double value,
    DateTime? measuredAt,
  }) async {}
}

/// The founder typed 92,2 on a Slovenian keyboard and the profile saved 922.
void main() {
  testWidgets('typing 92,2 as the current weight saves 92.2', (tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authSessionProvider.overrideWith((ref) => Stream.value(null)),
        syncStateProvider.overrideWith(
          (ref) => Stream.value(const SyncState(phase: SyncPhase.disabled)),
        ),
        measurementsRepositoryProvider.overrideWithValue(_Measurements()),
        activePhysiqueGoalProvider.overrideWith((ref) => Stream.value(null)),
        dreamPhysiqueSummaryProvider.overrideWith((ref) => Stream.value(null)),
        latestTdeeEstimateProvider.overrideWith((ref) => Stream.value(null)),
        levelProgressProvider.overrideWith((ref) => const Stream.empty()),
        funFactProvider.overrideWith((ref) async => null),
        effectiveTargetsProvider.overrideWith((ref, _) async => null),
      ],
    );
    addTearDown(container.dispose);
    final repository = container.read(localProfileRepositoryProvider);
    await repository.save(
      const Profile(
        goal: FitnessGoal.maintenance,
        activityLevel: ActivityLevel.lightlyActive,
        weightKg: 80,
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ProfileView()),
      ),
    );
    await tester.pumpAndSettle();
    final weight = find
        .byWidgetPredicate(
          (w) => w is TextField && (w.controller?.text ?? '').startsWith('80'),
        )
        .first;

    await tester.enterText(weight, '92,2');
    // The autosave waits for typing to stop.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(repository.currentProfile?.weightKg, 92.2);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(seconds: 8));
  });
}
