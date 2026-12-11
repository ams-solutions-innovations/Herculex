import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  Future<void> open({List<Override> overrides = const []}) async {
    db = await openTestDatabase();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 9, 12))),
        ...overrides,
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

  SleepRecord record(double hours) =>
      SleepRecord.fromHours(dateIso: isoBefore(0), totalHours: hours);

  test(
    'the score waits for the personal context instead of guessing',
    () async {
      await open();
      for (var back = 0; back < 14; back++) {
        await night(isoBefore(back), 8);
      }
      final sleep = record(8);
      container.listen(sleepScoreProvider(sleep), (_, _) {});

      expect(container.read(sleepScoreProvider(sleep)), isNull);

      await container.read(sleepScoreContextProvider(isoBefore(0)).future);
      final score = container.read(sleepScoreProvider(sleep));

      expect(score, isNotNull);
      expect(score!.contributions, isNotEmpty);
      expect(score.contributions.first.label, 'Duration');
    },
  );

  test('the score follows the goal', () async {
    await open();
    await night(isoBefore(0), 6);
    final sleep = record(6);
    container.listen(sleepScoreProvider(sleep), (_, _) {});
    await container.read(sleepScoreContextProvider(isoBefore(0)).future);

    final withDefaultGoal = container.read(sleepScoreProvider(sleep))!.score;
    await container.read(sleepTargetHoursProvider.notifier).set(6);
    await container.read(sleepScoreContextProvider(isoBefore(0)).future);

    expect(
      container.read(sleepScoreProvider(sleep))!.score,
      greaterThan(withDefaultGoal),
    );
  });

  test('without a readable history the population formula stands in', () async {
    await open(
      overrides: [
        nightFeaturesProvider.overrideWith(
          (ref) => Stream.error(StateError('no history')),
        ),
      ],
    );
    final sleep = record(8);
    final sub = container.listen(sleepScoreProvider(sleep), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    final score = sub.read();
    expect(score, isNotNull);
    expect(score!.contributions, isEmpty);
  });

  test('today has no score until a night is recorded', () async {
    await open();
    container.listen(todaySleepScoreProvider, (_, _) {});
    await container.read(todaySleepProvider.future);

    expect(container.read(todaySleepScoreProvider), isNull);
  });
}
