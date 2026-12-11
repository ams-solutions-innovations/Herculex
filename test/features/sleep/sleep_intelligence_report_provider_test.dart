import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late SharedPreferences prefs;

  Future<void> open(DateTime now) async {
    db = await openTestDatabase();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(now)),
      ],
    );
  }

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  String isoBefore(int daysBack) {
    final d = DateTime(2026, 12, 9).subtract(Duration(days: daysBack));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> night(String dateIso, double hours) => db
      .into(db.healthSamples)
      .insert(
        HealthSamplesCompanion.insert(
          dateIso: dateIso,
          kind: 'sleep_hours',
          value: hours,
        ),
      );

  Future<SleepIntelligenceReport> report(String iso) async {
    final sub = container.listen(sleepIntelligenceProvider(iso), (_, _) {});
    final r = await container.read(sleepIntelligenceProvider(iso).future);
    sub.close();
    return r;
  }

  test('a night with short sleep before it reports the debt', () async {
    await open(DateTime(2026, 12, 9, 12));
    for (var back = 0; back < 14; back++) {
      await night(isoBefore(back), 6);
    }

    final r = await report(isoBefore(0));

    expect(r.night?.dateIso, isoBefore(0));
    expect(r.debt.debtHours, greaterThan(2));
    expect(r.insights.map((i) => i.kind), contains(InsightKind.debt));
    expect(r.outlook, isNull, reason: 'before the afternoon there is none');
  });

  test('a night that was never recorded still has a report', () async {
    await open(DateTime(2026, 12, 9, 12));
    await night(isoBefore(1), 7);

    final r = await report(isoBefore(0));

    expect(r.night, isNull);
    expect(r.deviations, isEmpty);
    expect(r.insights.where((i) => i.kind == InsightKind.lastNight), isEmpty);
  });

  test('insights come sorted by priority', () async {
    await open(DateTime(2026, 12, 9, 12));
    for (var back = 0; back < 14; back++) {
      await night(isoBefore(back), 6);
    }

    final priorities = (await report(
      isoBefore(0),
    )).insights.map((i) => i.priority).toList();

    expect([...priorities]..sort((a, b) => b.compareTo(a)), priorities);
  });

  group('tonight', () {
    Future<void> lager() async {
      await db.into(db.recipes).insert(RecipesCompanion.insert(name: 'Test'));
      await db
          .into(db.foodEntries)
          .insert(
            FoodEntriesCompanion.insert(
              dateIso: '2026-12-09',
              meal: 'dinner',
              recipeId: const Value(1),
              snapshotBasis: const Value('recipe'),
              snapshotName: const Value('Lager'),
              snapshotKcal: const Value(150),
            ),
          );
    }

    test('in the afternoon today\'s drinks give an outlook', () async {
      await open(DateTime(2026, 12, 9, 16));
      for (var back = 0; back < 3; back++) {
        await night(isoBefore(back), 7.5);
      }
      await lager();

      final r = await report('2026-12-09');

      expect(r.outlook, isNotNull);
      expect(r.outlook!.exposuresToday, contains(DayExposure.alcohol));
      expect(r.outlook!.suggestions.map((s) => s.id), contains('alcohol'));
      expect(r.outlook!.isEmpty, isFalse);
    });

    test('the outlook is only for today\'s night', () async {
      await open(DateTime(2026, 12, 9, 16));
      await night(isoBefore(1), 7.5);
      await lager();

      expect((await report(isoBefore(1))).outlook, isNull);
    });

    test('before the afternoon there is no outlook', () async {
      await open(DateTime(2026, 12, 9, 14, 59));
      await night(isoBefore(0), 7.5);
      await lager();

      expect((await report('2026-12-09')).outlook, isNull);
    });
  });
}
