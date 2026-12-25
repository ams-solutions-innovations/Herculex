import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/solar_times.dart';
import 'package:herculex/core/utils/zone_coordinates.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

void main() {
  void expectWithin(DateTime actual, DateTime expected) => expect(
    actual.difference(expected).inSeconds.abs(),
    lessThanOrEqualTo(180),
    reason: '$actual, the almanac says $expected',
  );

  // US Naval Observatory, "Sun and Moon Data for One Day", 46.05 N 14.51 E
  // (aa.usno.navy.mil), read 2026-12-25.
  group('Ljubljana matches the almanac', () {
    test('in December: 07:42 and 16:20 CET', () {
      final sun = solarTimes(DateTime(2026, 12, 23), lat: 46.05, lon: 14.51)!;
      expectWithin(sun.sunrise, DateTime.utc(2026, 12, 23, 6, 42));
      expectWithin(sun.sunset, DateTime.utc(2026, 12, 23, 15, 20));
    });

    test('in June: 05:11 and 20:57 CEST', () {
      final sun = solarTimes(DateTime(2027, 6, 21), lat: 46.05, lon: 14.51)!;
      expectWithin(sun.sunrise, DateTime.utc(2027, 6, 21, 3, 11));
      expectWithin(sun.sunset, DateTime.utc(2027, 6, 21, 18, 57));
    });
  });

  // Apia is 13 hours ahead of UTC and 172 degrees west: its noon on the 23rd
  // is late on the 22nd in UTC.
  test('past the date line the day is the clock\'s, not UTC\'s', () {
    const offset = Duration(hours: 13);
    final sun = solarTimes(
      DateTime(2026, 12, 23),
      lat: -13.83,
      lon: -171.73,
      utcOffset: offset,
    )!;
    expect(sun.sunrise.add(offset).day, 23);
    expect(sun.sunset.add(offset).day, 23);
    expect(sun.sunset.add(offset).hour, inInclusiveRange(18, 19));
  });

  test('no sunrise or sunset in the polar night or under the midnight sun', () {
    expect(solarTimes(DateTime(2026, 12, 23), lat: 69.65, lon: 18.96), isNull);
    expect(solarTimes(DateTime(2027, 6, 21), lat: 69.65, lon: 18.96), isNull);
  });

  group('zone coordinates', () {
    test('Ljubljana has its own, not Belgrade', () {
      final at = zoneCoordinates('Europe/Ljubljana')!;
      expect(at.lat, closeTo(46.05, 0.05));
      expect(at.lon, closeTo(14.52, 0.05));
    });

    test('an old name finds the new one', () {
      expect(zoneCoordinates('Europe/Kiev'), zoneCoordinates('Europe/Kyiv'));
      expect(zoneCoordinates('Europe/Kyiv'), isNotNull);
      expect(zoneCoordinates('Asia/Calcutta'), isNotNull);
    });

    test('every Europe zone the zone database knows is in the table', () {
      tz.initializeTimeZones();
      final missing = [
        for (final name in tz.timeZoneDatabase.locations.keys)
          if (name.startsWith('Europe/') && zoneCoordinates(name) == null) name,
      ];
      expect(missing, isEmpty);
    });

    test('an unknown name has none', () {
      expect(zoneCoordinates('Mars/Olympus'), isNull);
      expect(zoneCoordinates('UTC'), isNull);
    });
  });
}
