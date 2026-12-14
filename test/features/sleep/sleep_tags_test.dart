import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/data/sleep_tags_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';
import '../../support/test_database.dart';

const _night = '2026-12-08';
const _key = 'sleep_tags_v1_2026-12-08';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sleep tags', () {
    test('the stored ids and their labels', () {
      expect(
        [for (final tag in SleepTag.values) (tag.id, tag.label)],
        [
          ('late_caffeine', 'Caffeine after 2 pm'),
          ('late_meal', 'Ate within 3 h of bed'),
          ('alcohol', 'Alcohol'),
          ('late_workout', 'Hard exercise late'),
          ('screens_in_bed', 'Screens in bed'),
          ('stress', 'Stressful day'),
          ('travel', 'Travel or time-zone change'),
          ('unwell', 'Felt off'),
        ],
      );
    });

    test('tags round-trip for a night', () async {
      final prefs = await _prefs();

      await SleepTagsRepository(
        prefs,
      ).setTags(_night, {SleepTag.stress, SleepTag.alcohol});

      final reopened = SleepTagsRepository(prefs);
      expect(reopened.tagsFor(_night), {SleepTag.alcohol, SleepTag.stress});
      expect(reopened.tagsFor('2026-12-07'), isEmpty);
      expect(prefs.getString(_key), 'alcohol,stress');
    });

    test('unknown tag ids are ignored', () async {
      final repo = SleepTagsRepository(
        await _prefs({
          _key: 'alcohol,from_a_newer_build,,stress',
          'sleep_tags_v1_2026-12-07': 'from_a_newer_build',
        }),
      );

      expect(repo.tagsFor(_night), {SleepTag.alcohol, SleepTag.stress});
      expect(repo.tagsFor('2026-12-07'), isEmpty);
      expect(repo.allSince('2026-12-01').keys, [_night]);
    });

    test('an empty set removes the key', () async {
      final prefs = await _prefs();
      final repo = SleepTagsRepository(prefs);
      await repo.setTags(_night, {SleepTag.travel});

      await repo.setTags(_night, {});

      expect(prefs.containsKey(_key), isFalse);
      expect(repo.tagsFor(_night), isEmpty);
    });

    test('allSince keeps the nights on or after the day', () async {
      final repo = SleepTagsRepository(
        await _prefs({
          'sleep_tags_v1_2026-11-30': 'stress',
          'sleep_tags_v1_2026-12-01': 'travel',
          _key: 'unwell',
          'sleep_goal_hours_v1': 8.0,
        }),
      );

      expect(repo.allSince('2026-12-01'), {
        '2026-12-01': {SleepTag.travel},
        _night: {SleepTag.unwell},
      });
    });

    test('sleep tags never sync', () async {
      expect(SyncedPreferenceKeys.isSynced(_key), isFalse);

      final prefs = await _prefs();
      await SleepTagsRepository(prefs).setTags(_night, {SleepTag.lateMeal});

      expect(prefs.getKeys(), isNotEmpty);
      expect(prefs.getKeys().where(SyncedPreferenceKeys.isSynced), isEmpty);
    });
  });

  group('sleep tags in the app', () {
    late AppDatabase db;
    late SharedPreferences prefs;
    late ProviderContainer container;

    setUp(() async {
      db = await openTestDatabase();
      prefs = await _prefs();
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

    SleepTagsRepository tags() => container.read(sleepTagsRepositoryProvider);

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    Future<void> saveNight(String dateIso) => container
        .read(sleepRepositoryProvider)
        .saveManualSleep(dateIso: dateIso, totalHours: 7);

    test('deleting a night removes its tags', () async {
      await saveNight('2026-12-07');
      await saveNight(_night);
      await tags().setTags('2026-12-07', {SleepTag.stress});
      await tags().setTags(_night, {SleepTag.alcohol});

      await container.read(sleepRepositoryProvider).deleteSleepForDate(_night);

      expect(tags().tagsFor(_night), isEmpty);
      expect(prefs.containsKey(_key), isFalse);
      expect(tags().tagsFor('2026-12-07'), {SleepTag.stress});
    });

    test('a night that could not be deleted keeps its tags', () async {
      await saveNight(_night);
      await tags().setTags(_night, {SleepTag.alcohol});
      await db.customStatement('DROP TABLE sleep_segments');

      await expectLater(
        container.read(sleepRepositoryProvider).deleteSleepForDate(_night),
        throwsA(anything),
      );

      expect(tags().tagsFor(_night), {SleepTag.alcohol});
    });

    test("a night's tags update when they are saved", () async {
      final provider = sleepTagsForNightProvider(_night);
      final sub = container.listen(provider, (_, _) {});
      expect(await container.read(provider.future), isEmpty);

      await tags().setTags(_night, {SleepTag.lateWorkout});
      await settle();
      expect(sub.read().requireValue, {SleepTag.lateWorkout});

      await tags().deleteFor(_night);
      await settle();
      expect(sub.read().requireValue, isEmpty);
    });

    test('all tags covers the last 180 days and stays current', () async {
      // 180 days before 8 December 2026 is 11 June.
      await tags().setTags('2026-06-10', {SleepTag.stress});
      await tags().setTags('2026-06-11', {SleepTag.travel});
      final sub = container.listen(allSleepTagsProvider, (_, _) {});
      expect(await container.read(allSleepTagsProvider.future), {
        '2026-06-11': {SleepTag.travel},
      });

      await tags().setTags(_night, {SleepTag.unwell});
      await settle();

      expect(sub.read().requireValue, {
        '2026-06-11': {SleepTag.travel},
        _night: {SleepTag.unwell},
      });
    });

    test('a different account signing in clears the tags', () async {
      await tags().setTags(_night, {SleepTag.alcohol});

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: true);

      expect(tags().allSince('0000-01-01'), isEmpty);
    });
  });
}
