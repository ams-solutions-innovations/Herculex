import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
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
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 8, 12))),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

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
      Future<void>.delayed(const Duration(milliseconds: 50));

  // The history import writes in the background, after the screen is open.
  test('the trend picks up nights written after it was first read', () async {
    final sub = container.listen(sleepHistoryProvider(30), (_, _) {});
    expect(await container.read(sleepHistoryProvider(30).future), isEmpty);

    await night('2026-12-08', 7);
    await settle();
    expect(sub.read().requireValue, hasLength(1));

    await night('2026-12-07', 6.5);
    await settle();
    expect(sub.read().requireValue.map((r) => r.dateIso), [
      '2026-12-08',
      '2026-12-07',
    ]);
  });

  test('the selected night updates when its sleep arrives', () async {
    final sub = container.listen(selectedSleepRecordProvider, (_, _) {});
    expect(await container.read(selectedSleepRecordProvider.future), isNull);

    await night('2026-12-08', 7.25);
    await settle();

    expect(sub.read().requireValue?.totalHours, 7.25);
  });
}
