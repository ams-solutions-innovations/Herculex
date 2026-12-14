import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';

import 'fixtures.dart';

/// A night filed under [iso], slept from [bedHour] on the evening before
/// (or on [iso] itself when [bedHour] is below 12) until [wakeHour] on [iso].
NightFeatures _night(
  String iso, {
  required double bedHour,
  required double wakeHour,
  bool isManual = false,
  bool withTimes = true,
}) {
  final d = dateOf(iso);
  DateTime at(DateTime day, double h) =>
      DateTime(day.year, day.month, day.day, h.floor(), ((h % 1) * 60).round());
  final bedDay = bedHour >= 12 ? DateTime(d.year, d.month, d.day - 1) : d;
  final bed = at(bedDay, bedHour);
  final wake = at(d, wakeHour);
  return NightFeatures(
    dateIso: iso,
    isManual: isManual,
    totalSleepMin: wake.difference(bed).inMinutes.toDouble(),
    bedtime: withTimes ? bed : null,
    wakeTime: withTimes ? wake : null,
  );
}

List<NightFeatures> _regular(int count, String endIso) {
  final end = dateOf(endIso);
  return [
    for (var i = count - 1; i >= 0; i--)
      _night(
        isoOf(DateTime(end.year, end.month, end.day - i)),
        bedHour: 23,
        wakeHour: 7,
      ),
  ];
}

void main() {
  const asOf = '2026-12-08'; // a Tuesday

  group('regularity (SRI)', () {
    test('identical 23:00-07:00 nights give SRI 100', () {
      final r = computeRhythm(_regular(14, asOf), asOfIso: asOf);
      expect(r.sri, closeTo(100, 1e-9));
      expect(r.sriPairs, 12);
    });

    test('SRI needs five observed day pairs', () {
      // k consecutive nights observe k - 1 days and give k - 2 pairs.
      expect(computeRhythm(_regular(6, asOf), asOfIso: asOf).sri, isNull);
      expect(computeRhythm(_regular(6, asOf), asOfIso: asOf).sriPairs, 4);
      final five = computeRhythm(_regular(7, asOf), asOfIso: asOf);
      expect(five.sriPairs, 5);
      expect(five.sri, closeTo(100, 1e-9));
    });

    test('SRI survives a daylight-saving change', () {
      // Same wall times across 2026-03-29 (clocks change in Europe).
      final r = computeRhythm(
        _regular(14, '2026-04-03'),
        asOfIso: '2026-04-03',
      );
      expect(r.sri, closeTo(100, 1e-9));
    });

    test('alternating 23:00 and 03:00 bedtimes lower SRI below 80', () {
      final end = dateOf(asOf);
      final nights = [
        for (var i = 13; i >= 0; i--)
          _night(
            isoOf(DateTime(end.year, end.month, end.day - i)),
            bedHour: i.isEven ? 23 : 3,
            wakeHour: 7,
          ),
      ];
      final r = computeRhythm(nights, asOfIso: asOf);
      expect(r.sri, lessThan(80));
      expect(r.sri, closeTo(66.7, 1.0));
    });

    test('a gap makes the days around it unobserved, not irregular', () {
      final nights = _regular(14, asOf)
        ..removeWhere((n) => n.dateIso == '2026-12-04');
      final r = computeRhythm(nights, asOfIso: asOf);
      expect(r.sri, closeTo(100, 1e-9));
      expect(r.sriPairs, lessThan(12));
    });

    test('manual nights and nights without times are skipped', () {
      final nights = [
        for (final n in _regular(14, asOf))
          if (n.dateIso == '2026-12-05')
            _night(n.dateIso, bedHour: 4, wakeHour: 15, isManual: true)
          else if (n.dateIso == '2026-12-03')
            _night(n.dateIso, bedHour: 4, wakeHour: 15, withTimes: false)
          else
            n,
      ];
      final r = computeRhythm(nights, asOfIso: asOf);
      expect(r.sri, closeTo(100, 1e-9));
    });

    test('nights after the viewed night are ignored', () {
      // Nights from 29 November to 8 December fall in the window: 10 nights,
      // 9 observed days, 8 pairs, as if the later nights did not exist.
      final r = computeRhythm(
        _regular(14, '2026-12-12'),
        asOfIso: '2026-12-08',
      );
      expect(r.sriPairs, 8);
      expect(
        r.sriPairs,
        computeRhythm(_regular(10, asOf), asOfIso: asOf).sriPairs,
      );
    });
  });

  group('timing spread and usual times', () {
    test('steady nights have no spread and a usual bedtime of 23:00', () {
      final r = computeRhythm(_regular(14, asOf), asOfIso: asOf);
      expect(r.bedtimeSdMin, closeTo(0, 0.01));
      expect(r.wakeSdMin, closeTo(0, 0.01));
      expect(r.usualBedtimeMinute, 23 * 60);
      expect(r.usualMidpointMinute, 3 * 60);
    });

    test('bedtimes that straddle midnight are not averaged to midday', () {
      final end = dateOf(asOf);
      final nights = [
        for (var i = 9; i >= 0; i--)
          _night(
            isoOf(DateTime(end.year, end.month, end.day - i)),
            bedHour: i.isEven ? 23.5 : 0.5,
            wakeHour: 7,
          ),
      ];
      final r = computeRhythm(nights, asOfIso: asOf);
      expect(r.usualBedtimeMinute, anyOf(0, 1439, inInclusiveRange(0, 20)));
      expect(r.bedtimeSdMin, closeTo(30, 6));
    });

    test('fewer than five nights with times give no spread', () {
      final r = computeRhythm(_regular(4, asOf), asOfIso: asOf);
      expect(r.bedtimeSdMin, isNull);
      expect(r.wakeSdMin, isNull);
      expect(r.usualBedtimeMinute, isNull);
    });
  });

  group('weekend shift', () {
    List<NightFeatures> weekdaysAndWeekends() {
      final end = dateOf('2026-12-08');
      return [
        for (var i = 27; i >= 0; i--)
          () {
            final d = DateTime(end.year, end.month, end.day - i);
            final free =
                d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
            return free
                ? _night(isoOf(d), bedHour: 1, wakeHour: 10)
                : _night(isoOf(d), bedHour: 23, wakeHour: 7);
          }(),
      ];
    }

    test('is the midpoint difference between weekend and weekday nights', () {
      final r = computeRhythm(weekdaysAndWeekends(), asOfIso: asOf);
      expect(r.weekendShiftMin, closeTo(150, 1));
      expect(r.weekendLaterMin, closeTo(150, 1));
      expect(r.freeNights, 8);
      expect(r.workNights, 20);
    });

    test('is negative when weekend sleep comes earlier', () {
      final end = dateOf('2026-12-08');
      final nights = [
        for (var i = 27; i >= 0; i--)
          () {
            final d = DateTime(end.year, end.month, end.day - i);
            final free =
                d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
            return free
                ? _night(isoOf(d), bedHour: 22, wakeHour: 6)
                : _night(isoOf(d), bedHour: 23, wakeHour: 7);
          }(),
      ];

      final r = computeRhythm(nights, asOfIso: asOf);

      expect(r.weekendLaterMin, closeTo(-60, 1));
      expect(r.weekendShiftMin, closeTo(60, 1));
    });

    test('gives the usual bedtime before work days and before free days', () {
      final r = computeRhythm(weekdaysAndWeekends(), asOfIso: asOf);

      // 23:00 and 01:00 sit on either side of midnight.
      expect(r.weekdayBedtimeMinute, 23 * 60);
      expect(r.weekendBedtimeMinute, 60);
    });

    test('needs two free nights and three others', () {
      final one = [
        _night('2026-12-06', bedHour: 1, wakeHour: 10), // Sunday
        _night('2026-12-02', bedHour: 23, wakeHour: 7),
        _night('2026-12-03', bedHour: 23, wakeHour: 7),
        _night('2026-12-04', bedHour: 23, wakeHour: 7),
      ];
      final r = computeRhythm(one, asOfIso: asOf);
      expect(r.weekendShiftMin, isNull);
      expect(r.weekendBedtimeMinute, isNull);
      expect(r.freeNights, 1);
      expect(r.workNights, 3);
    });
  });
}
