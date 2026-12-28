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
import 'package:herculex/features/profile/data/local_profile_repository.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Measurements extends Fake implements MeasurementsRepository {
  final weighIns = <double>[];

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
  }) async {
    if (metric == 'bodyweight') weighIns.add(value);
  }
}

Finder _field(String text) =>
    find.byWidgetPredicate((w) => w is TextField && w.controller?.text == text);

Future<(LocalProfileRepository, _Measurements, ProviderContainer)> _openProfile(
  WidgetTester tester,
) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final measurements = _Measurements();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authSessionProvider.overrideWith((ref) => Stream.value(null)),
      syncStateProvider.overrideWith(
        (ref) => Stream.value(const SyncState(phase: SyncPhase.disabled)),
      ),
      measurementsRepositoryProvider.overrideWithValue(measurements),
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
      ageYears: 27,
      weightKg: 90,
    ),
  );
  measurements.weighIns.clear();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ProfileView()),
    ),
  );
  await tester.pumpAndSettle();
  return (repository, measurements, container);
}

/// Types into a field and waits out the autosave.
Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field.first, text);
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(const SizedBox.shrink());
  container.dispose();
  await tester.pump(const Duration(seconds: 8));
}

void main() {
  testWidgets('a weigh-in logged elsewhere shows after editing the profile', (
    tester,
  ) async {
    final (repository, measurements, container) = await _openProfile(tester);
    await _type(tester, _field('27'), '28');

    // Logged on another screen: the profile follows the newest weigh-in.
    await repository.save(
      repository.currentProfile!.copyWith(weightKg: 92.1),
      syncToLog: false,
    );
    await tester.pumpAndSettle();

    expect(_field('92.1'), findsOneWidget);

    // The next save must not put the old weight back.
    await _type(tester, _field('28'), '29');
    expect(repository.currentProfile?.weightKg, 92.1);
    expect(measurements.weighIns, isEmpty);
    await _close(tester, container);
  });

  testWidgets('a weight being typed is not rewritten under the cursor', (
    tester,
  ) async {
    final (repository, _, container) = await _openProfile(tester);

    await _type(tester, _field('90'), '91.');

    expect(repository.currentProfile?.weightKg, 91);
    expect(_field('91.'), findsOneWidget);
    await _close(tester, container);
  });
}
