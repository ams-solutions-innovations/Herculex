import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_health_adapter.dart';
import '../../support/night_vitals_fixtures.dart';
import '../../support/test_database.dart';

const _hr = HealthDataType.HEART_RATE;
const _spo2 = HealthDataType.BLOOD_OXYGEN;
const _backfilled = 'health_night_vitals_backfilled_v1';
const _failedPasses = 'health_night_vitals_failed_passes_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clock = FakeClock(DateTime(2026, 12, 7, 12));
  late AppDatabase db;
  late SharedPreferences prefs;
  late FakeHealthAdapter health;
  late DebugPrintCallback printBefore;

  HealthService service() => nightVitalsService(db, clock, health, prefs);

  setUp(() async {
    printBefore = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    // Health Connect: definite answers, nothing granted yet.
    health = FakeHealthAdapter()
      ..definiteAnswers = true
      ..grantedReads = {};
  });
  tearDown(() async {
    debugPrint = printBefore;
    await db.close();
  });

  test('one granted vital counts; heart rate alone does not', () async {
    health.grantedReads = {_hr};
    expect(
      await service().hasNightVitalsAccess(),
      isFalse,
      reason: 'heart rate comes with the health sync',
    );
    health.grantedReads = {_hr, _spo2};
    expect(await service().hasNightVitalsAccess(), isTrue);
  });

  test('HealthKit will not say: the remembered grant decides', () async {
    health.definiteAnswers = false;
    expect(await service().hasNightVitalsAccess(), isFalse);
    expect(await service().requestNightVitalsAccess(), isTrue);
    expect(await service().hasNightVitalsAccess(), isTrue, reason: 'relaunch');
  });

  test('a definite no from the OS wins over the remembered grant', () async {
    await prefs.setBool(HealthGrantStore.nightVitalsKey, true);
    expect(await service().hasNightVitalsAccess(), isFalse);
  });

  test('a refused request is not remembered', () async {
    health
      ..definiteAnswers = false
      ..authorize = false;
    expect(await service().requestNightVitalsAccess(), isFalse);
    expect(prefs.getBool(HealthGrantStore.nightVitalsKey), isNull);
  });

  test(
    'declining every new vital is a no, though heart rate makes Health Connect say yes',
    () async {
      health
        ..grantedReads =
            {_hr} // granted to the health sync
        ..grantOnRequest = {}; // nothing ticked on the prompt
      expect(await service().requestNightVitalsAccess(), isFalse);
      expect(prefs.getBool(HealthGrantStore.nightVitalsKey), isNull);
    },
  );

  test('a granted request reads the 120 nights again', () async {
    // Types or history granted later reach nights read before without them.
    await prefs.setBool(_backfilled, true);
    await prefs.setInt(_failedPasses, 3);
    expect(await service().requestNightVitalsAccess(), isTrue);
    expect(prefs.getBool(_backfilled), isNull);
    expect(prefs.getInt(_failedPasses), isNull);
  });

  group('Health Connect history', () {
    setUp(() => health.historyAvailable = true);

    test('is asked for once the vitals are granted', () async {
      expect(await service().requestNightVitalsAccess(), isTrue);
      expect(health.historyRequests, 1);
    });

    test(
      'a decline changes nothing and is not asked again on its own',
      () async {
        health.authorizeHistory = false;
        final s = service();
        expect(await s.requestNightVitalsAccess(), isTrue);
        expect(await s.hasNightVitalsAccess(), isTrue);
        expect(prefs.getBool(HealthGrantStore.nightVitalsKey), isTrue);

        await s.runDailySync();
        await s.nightVitalsCatchUp;
        expect(health.historyRequests, 1);
      },
    );

    test(
      'is not asked for when granted, missing, or the vitals were refused',
      () async {
        health.historyAuthorized = true;
        expect(await service().requestNightVitalsAccess(), isTrue);
        health
          ..historyAuthorized = false
          ..historyAvailable = false;
        expect(await service().requestNightVitalsAccess(), isTrue);
        health
          ..historyAvailable = true
          ..grantedReads = {}
          ..authorize = false;
        expect(await service().requestNightVitalsAccess(), isFalse);
        expect(health.historyRequests, 0);
      },
    );

    test('the manifest declares it (ruling D20)', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(
        manifest,
        contains('android.permission.health.READ_HEALTH_DATA_HISTORY'),
      );
    });
  });
}
