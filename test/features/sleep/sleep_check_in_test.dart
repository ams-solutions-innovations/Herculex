import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

const _day = '2026-12-14';
const _key = 'sleep_check_in_v1_2026-12-14';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

SleepCheckIn _checkIn({
  String dateIso = _day,
  SleepMood mood = SleepMood.poor,
  Set<MorningFeeling> feelings = const {},
  String? note,
}) => SleepCheckIn(
  dateIso: dateIso,
  mood: mood,
  feelings: feelings,
  note: note,
  savedAt: DateTime(2026, 12, 14, 7, 30),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('what a check-in holds', () {
    test('the stored feeling ids and their labels', () {
      expect(
        [for (final f in MorningFeeling.values) (f.id, f.label)],
        [
          ('woke_often', 'Woke up a lot'),
          ('vivid_dreams', 'Vivid dreams'),
          ('too_hot', 'Too hot'),
          ('groggy', 'Groggy'),
          ('headache', 'Headache'),
        ],
      );
      expect(
        [for (final m in SleepMood.values) (m.value, m.label)],
        [(1, 'Awful'), (2, 'Poor'), (3, 'Okay'), (4, 'Good'), (5, 'Great')],
      );
    });

    test('only a clear disagreement with the watch is called out', () {
      const cases = [
        (SleepMood.awful, SleepRecoveryCategory.optimal, FeltVsMeasured.worse),
        (SleepMood.poor, SleepRecoveryCategory.prime, FeltVsMeasured.worse),
        (SleepMood.good, SleepRecoveryCategory.deficit, FeltVsMeasured.better),
        (
          SleepMood.great,
          SleepRecoveryCategory.critical,
          FeltVsMeasured.better,
        ),
        (SleepMood.okay, SleepRecoveryCategory.prime, FeltVsMeasured.agrees),
        (SleepMood.poor, SleepRecoveryCategory.fair, FeltVsMeasured.agrees),
        (SleepMood.poor, SleepRecoveryCategory.deficit, FeltVsMeasured.agrees),
      ];
      for (final (mood, night, expected) in cases) {
        expect(
          compareFeltToMeasured(mood, night),
          expected,
          reason: '${mood.name} on a ${night.name} night',
        );
      }
    });

    test('the notification carries the day it asks about', () {
      expect(sleepCheckInDateFromPayload(sleepCheckInPayload(_day)), _day);
      expect(sleepCheckInDateFromPayload('sleep_outlook'), isNull);
      expect(sleepCheckInDateFromPayload('sleep_check_in:today'), isNull);
      expect(sleepCheckInDateFromPayload(null), isNull);
    });

    test('the three answers on the notification', () {
      expect(
        [for (final a in SleepCheckInAnswer.values) (a.label, a.mood)],
        [
          ('Great', SleepMood.great),
          ('Okay', SleepMood.okay),
          ('Rough', SleepMood.poor),
        ],
      );
      expect(
        SleepCheckInAnswer.moodFor(SleepCheckInAnswer.rough.actionId),
        SleepMood.poor,
      );
      expect(SleepCheckInAnswer.moodFor('something_else'), isNull);
      expect(SleepCheckInAnswer.moodFor(null), isNull);
    });
  });

  group('when the question is due', () {
    List<DateTime> times({
      required DateTime now,
      int? usualWakeMinute,
      Set<String> settled = const {},
    }) => sleepCheckInTimes(
      now: now,
      usualWakeMinute: usualWakeMinute,
      isSettled: settled.contains,
    );

    test('20 minutes after the usual wake time, a week ahead', () {
      final due = times(
        now: DateTime(2026, 12, 14, 5),
        usualWakeMinute: 6 * 60 + 40,
      );
      expect(due.first, DateTime(2026, 12, 14, 7));
      expect(due.last, DateTime(2026, 12, 20, 7));
      expect(due, hasLength(7));
    });

    test('at 08:00 until the usual wake time is known', () {
      expect(
        times(now: DateTime(2026, 12, 14, 5)).first,
        DateTime(2026, 12, 14, 8),
      );
    });

    test('a morning that has passed or is answered is left out', () {
      final due = times(
        now: DateTime(2026, 12, 14, 8),
        settled: {'2026-12-16'},
      );
      expect(due.map((d) => d.day), [15, 17, 18, 19, 20]);
    });
  });

  group('storage on this phone', () {
    late SharedPreferences prefs;
    late SleepCheckInRepository repo;

    Future<void> open([Map<String, Object> values = const {}]) async {
      prefs = await _prefs(values);
      repo = SleepCheckInRepository(prefs);
      addTearDown(repo.dispose);
    }

    test('saves and reads back a whole check-in', () async {
      await open();
      await repo.save(
        _checkIn(
          feelings: {MorningFeeling.groggy, MorningFeeling.tooHot},
          note: 'neighbours were loud',
        ),
      );

      final read = SleepCheckInRepository(prefs).forDate(_day)!;
      expect(read.mood, SleepMood.poor);
      expect(read.feelings, {MorningFeeling.groggy, MorningFeeling.tooHot});
      expect(read.note, 'neighbours were loud');
      expect(read.savedAt, DateTime(2026, 12, 14, 7, 30));
      expect(prefs.getKeys(), {_key});
    });

    test('skips a feeling written by a newer build', () async {
      await open({
        _key: jsonEncode({
          'mood': 4,
          'feelings': ['groggy', 'sleepwalked'],
          'savedAt': '2026-12-14T07:30:00.000',
        }),
      });
      expect(repo.forDate(_day)!.feelings, {MorningFeeling.groggy});
    });

    test('a broken or unknown rating reads as no check-in', () async {
      for (final raw in ['not json', '[]', '{}', '{"mood":9}']) {
        await open({_key: raw});
        expect(repo.forDate(_day), isNull, reason: raw);
      }
    });

    test('a quick answer keeps the reasons and the note', () async {
      await open();
      await repo.save(
        _checkIn(feelings: {MorningFeeling.headache}, note: 'late night'),
      );
      await repo.saveMood(_day, SleepMood.great, DateTime(2026, 12, 14, 9));

      final read = repo.forDate(_day)!;
      expect(read.mood, SleepMood.great);
      expect(read.feelings, {MorningFeeling.headache});
      expect(read.note, 'late night');
      expect(read.savedAt, DateTime(2026, 12, 14, 9));
    });

    test('a morning is settled once rated or skipped', () async {
      await open();
      expect(repo.isSettled(_day), isFalse);

      await repo.skip(_day);
      expect(repo.isSkipped(_day), isTrue);
      expect(repo.isSettled(_day), isTrue);
      expect(repo.isSettled('2026-12-15'), isFalse);

      await repo.save(_checkIn(dateIso: '2026-12-15'));
      expect(repo.isSettled('2026-12-15'), isTrue);
    });

    test('reads the days since a date, and deletes one', () async {
      await open();
      await repo.save(_checkIn(dateIso: '2026-12-01'));
      await repo.save(_checkIn());
      await repo.skip('2026-12-13');

      expect(repo.allSince('2026-12-10').keys, [_day]);
      await repo.delete(_day);
      expect(repo.forDate(_day), isNull);
    });

    test('tells its listeners about every write', () async {
      await open();
      var events = 0;
      final sub = repo.changes.listen((_) => events++);
      addTearDown(sub.cancel);

      await repo.save(_checkIn());
      await repo.saveMood(_day, SleepMood.okay, DateTime(2026, 12, 14, 9));
      await repo.skip('2026-12-15');
      await repo.delete(_day);
      await Future<void>.delayed(Duration.zero);
      expect(events, 4);
    });

    test('sees a rating written behind its back after a reload', () async {
      await open();
      var events = 0;
      final sub = repo.changes.listen((_) => events++);
      addTearDown(sub.cancel);
      // What the notification isolate does: straight to disk, past the cache.
      SharedPreferences.setMockInitialValues({
        _key: jsonEncode({'mood': 2, 'savedAt': '2026-12-14T07:30:00.000'}),
      });
      expect(repo.forDate(_day), isNull);

      await repo.reloadFromDisk();
      await Future<void>.delayed(Duration.zero);
      expect(repo.forDate(_day)!.mood, SleepMood.poor);
      expect(events, 1);
    });

    test('a different account signing in clears them', () async {
      final AppDatabase db = await openTestDatabase();
      addTearDown(db.close);
      await open();
      await repo.save(_checkIn());
      await repo.skip('2026-12-13');

      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: true);

      expect(prefs.getKeys().where((k) => k.startsWith('sleep_')), isEmpty);
    });
  });
}
