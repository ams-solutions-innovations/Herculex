import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/measurements/application/log_bodyweight.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/test_database.dart';

void main() {
  final now = DateTime(2026, 12, 7, 8, 30);
  late AppDatabase db;
  late FakeHealthAdapter health;

  setUp(() async {
    db = await openTestDatabase();
    health = FakeHealthAdapter();
  });
  tearDown(() => db.close());

  /// Logs [kg] the way the weight sheets do, from a widget's ref.
  Future<void> log(
    WidgetTester tester,
    double kg, {
    PlatformCapabilities caps = const PlatformCapabilities(
      isWeb: false,
      platform: TargetPlatform.iOS,
    ),
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final grants = HealthGrantStore(prefs);
    await grants.remember(true);
    final clock = FakeClock(now);
    late WidgetRef widgetRef;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(clock),
          platformCapabilitiesProvider.overrideWithValue(caps),
          measurementsRepositoryProvider.overrideWithValue(
            MeasurementsRepository(db),
          ),
          healthServiceProvider.overrideWithValue(
            HealthService(db, clock, health: health, grants: grants),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            widgetRef = ref;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.runAsync(() async {
      await logBodyweight(widgetRef, WeighInInput(kg: kg, measuredAt: now));
      // The Health write is not awaited by the log: let it land.
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
  }

  Future<List<BodyMeasurementData>> rows(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.bodyMeasurements).get()))!;

  testWidgets("logs today's bodyweight and mirrors it to Health", (
    tester,
  ) async {
    await log(tester, 82.4);

    final logged = await rows(tester);
    expect(logged.map((r) => (r.dateIso, r.metric, r.value)), [
      ('2026-12-07', 'bodyweight', 82.4),
    ]);
    expect(health.writes, [
      (type: HealthDataType.WEIGHT, value: 82.4, at: now),
    ]);
  });

  testWidgets('a Health failure still keeps the weigh-in', (tester) async {
    health.writeError = HealthException(HealthDataType.WEIGHT, 'boom');
    await log(tester, 82.4);

    expect((await rows(tester)).map((r) => r.value), [82.4]);
  });

  testWidgets('no Health write on a platform without Health', (tester) async {
    await log(tester, 82.4, caps: const PlatformCapabilities.web());

    expect((await rows(tester)).map((r) => r.value), [82.4]);
    expect(health.writes, isEmpty);
  });
}
