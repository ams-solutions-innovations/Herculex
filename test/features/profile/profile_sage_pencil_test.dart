import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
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

/// With no avatar the badge is filled with the theme's primary.
void main() {
  testWidgets('the edit pencil reads with no avatar in sage', (tester) async {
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
        child: MaterialApp(
          theme: AppTheme.buildTheme(
            Brightness.light,
            AppColorTheme.classicBlue,
            HxDesign.sage,
          ),
          home: const ProfileView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pencil = tester.widget<Icon>(find.byIcon(Icons.edit).first);
    final hx = tester.element(find.byIcon(Icons.edit).first).hx;
    expect(pencil.color, hx.onPrimary);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(seconds: 8));
  });
}
