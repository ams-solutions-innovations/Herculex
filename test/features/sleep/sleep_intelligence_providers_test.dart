import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = await openTestDatabase();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 9, 12))),
      ],
    );
  });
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

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 150));

  // Every third night follows a day with alcohol and is two hours shorter.
  Future<void> seedForty() async {
    final tags = container.read(sleepTagsRepositoryProvider);
    for (var back = 0; back < 40; back++) {
      final drank = back % 3 == 0;
      await night(isoBefore(back), (drank ? 6.0 : 8.0) + (back % 5) * 0.05);
      if (drank) await tags.setTags(isoBefore(back), {SleepTag.alcohol});
    }
  }

  test('the nights come back oldest first', () async {
    await night('2026-12-08', 7);
    await night('2026-12-07', 6);

    final nights = await container.read(nightFeaturesProvider.future);

    expect(nights.map((n) => n.dateIso), ['2026-12-07', '2026-12-08']);
  });

  test('every night gets its exposures', () async {
    await seedForty();

    final exposures = await container.read(dayExposuresProvider.future);

    expect(exposures, hasLength(40));
    expect(exposures[isoBefore(0)], contains(DayExposure.alcohol));
    expect(exposures[isoBefore(1)], isNot(contains(DayExposure.alcohol)));
  });

  test('with too few nights there are no patterns', () async {
    await night('2026-12-08', 7);

    expect(await container.read(personalPatternsProvider.future), isEmpty);
  });

  test('short nights after alcohol are found', () async {
    await seedForty();

    final patterns = await container.read(personalPatternsProvider.future);

    final found = patterns.where(
      (p) =>
          p.exposure == DayExposure.alcohol &&
          p.outcome == PatternOutcome.totalSleep,
    );
    expect(found, hasLength(1));
    expect(found.single.isWorse, isTrue);
    expect(found.single.nWith, 14);
  });

  test('patterns refresh when a night is written', () async {
    await seedForty();
    final sub = container.listen(personalPatternsProvider, (_, _) {});
    await container.read(personalPatternsProvider.future);

    // One more night after alcohol, older than the rest.
    await container.read(sleepTagsRepositoryProvider).setTags(isoBefore(41), {
      SleepTag.alcohol,
    });
    await night(isoBefore(41), 6);
    await settle();

    final patterns = await container.read(personalPatternsProvider.future);
    final found = patterns.singleWhere(
      (p) =>
          p.exposure == DayExposure.alcohol &&
          p.outcome == PatternOutcome.totalSleep,
    );
    expect(found.nWith, 15);
    sub.close();
  });

  test('a tag written later reaches the exposures', () async {
    await night('2026-12-08', 7);
    final sub = container.listen(dayExposuresProvider, (_, _) {});
    expect(
      (await container.read(dayExposuresProvider.future))['2026-12-08'],
      isNot(contains(DayExposure.stress)),
    );

    await container.read(sleepTagsRepositoryProvider).setTags('2026-12-08', {
      SleepTag.stress,
    });
    await settle();

    expect(
      (await container.read(dayExposuresProvider.future))['2026-12-08'],
      contains(DayExposure.stress),
    );
    sub.close();
  });
}
