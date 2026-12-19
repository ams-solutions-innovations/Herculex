import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/data/wake_alarm_store.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('windDownAtFor', () {
    test('is 45 minutes before bed', () {
      final at = windDownAtFor(
        DateTime(2026, 12, 20, 22, 45),
        now: DateTime(2026, 12, 20, 18),
      );
      expect(at, DateTime(2026, 12, 20, 22));
    });

    test('is null once that moment has passed', () {
      expect(
        windDownAtFor(
          DateTime(2026, 12, 20, 22, 45),
          now: DateTime(2026, 12, 20, 22, 30),
        ),
        isNull,
      );
    });

    test('is null at the very moment', () {
      expect(
        windDownAtFor(
          DateTime(2026, 12, 20, 22, 45),
          now: DateTime(2026, 12, 20, 22),
        ),
        isNull,
      );
    });
  });

  group('firstSessionStart', () {
    final day = DateTime(2026, 12, 21);
    ({String status, int? startMinutes}) s(String status, int? m) =>
        (status: status, startMinutes: m);

    test('is the earliest session that is still to come', () {
      expect(
        firstSessionStart(day, [
          s(ScheduleStatus.planned, 18 * 60),
          s(ScheduleStatus.planned, 7 * 60 + 30),
        ]),
        DateTime(2026, 12, 21, 7, 30),
      );
    });

    test('skips sessions that are done, skipped or moved away', () {
      expect(
        firstSessionStart(day, [
          s(ScheduleStatus.done, 6 * 60),
          s(ScheduleStatus.skipped, 6 * 60),
          s(ScheduleStatus.moved, 6 * 60),
          s(ScheduleStatus.planned, 17 * 60),
        ]),
        DateTime(2026, 12, 21, 17),
      );
    });

    test('a session already started still counts', () {
      expect(
        firstSessionStart(day, [s(ScheduleStatus.inProgress, 8 * 60)]),
        DateTime(2026, 12, 21, 8),
      );
    });

    test('is null when no session has a time', () {
      expect(firstSessionStart(day, [s(ScheduleStatus.planned, null)]), isNull);
      expect(firstSessionStart(day, const []), isNull);
    });
  });

  group('WakeAlarmStore', () {
    late WakeAlarmStore store;
    final now = DateTime(2026, 12, 20, 22);
    final setting = WakeAlarmSetting(
      alarm: DateTime(2026, 12, 21, 6, 30),
      mode: WakeAlarmMode.recommended,
      windDownAt: DateTime(2026, 12, 20, 22),
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = WakeAlarmStore(await SharedPreferences.getInstance());
    });

    test('holds nothing until an alarm is saved', () {
      expect(store.read(now), isNull);
      expect(store.ownMinuteOfDay, isNull);
    });

    test('gives back what was saved', () async {
      await store.save(setting);
      expect(store.read(now), setting);
    });

    test('keeps an alarm with no wind-down reminder as such', () async {
      final plain = WakeAlarmSetting(
        alarm: DateTime(2026, 12, 21, 7),
        mode: WakeAlarmMode.own,
      );
      await store.save(plain);
      expect(store.read(now), plain);
      expect(store.read(now)?.windDownAt, isNull);
    });

    test('an alarm that has gone off is not set any more', () async {
      await store.save(setting);
      expect(store.read(DateTime(2026, 12, 21, 6, 31)), isNull);
      expect(store.read(setting.alarm), isNull);
    });

    test('clear takes it back', () async {
      await store.save(setting);
      await store.clear();
      expect(store.read(now), isNull);
    });

    test('an unreadable value reads as no alarm', () async {
      SharedPreferences.setMockInitialValues({WakeAlarmStore.key: 'not json'});
      expect(
        WakeAlarmStore(await SharedPreferences.getInstance()).read(now),
        isNull,
      );
      SharedPreferences.setMockInitialValues({
        WakeAlarmStore.key: '{"alarm":"soon","mode":"own"}',
      });
      expect(
        WakeAlarmStore(await SharedPreferences.getInstance()).read(now),
        isNull,
      );
      SharedPreferences.setMockInitialValues({
        WakeAlarmStore.key: '{"alarm":1,"mode":"loud"}',
      });
      expect(
        WakeAlarmStore(await SharedPreferences.getInstance()).read(now),
        isNull,
      );
    });

    test('remembers the time the person picked', () async {
      await store.saveOwnMinuteOfDay(6 * 60 + 40);
      expect(store.ownMinuteOfDay, 400);
    });

    test('keeps the morning it wakes the person as the check-in date', () {
      expect(setting.nightIso, '2026-12-21');
    });
  });
}
