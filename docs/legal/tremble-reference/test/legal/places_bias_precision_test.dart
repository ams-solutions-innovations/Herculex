import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tremble/src/core/places_service.dart';

/// Guards the one flow where a Tremble user's coordinates leave the device for
/// a third party (Data Truth Table **L5**, ADR-017).
///
/// Gym search POSTs the device position to `places.googleapis.com` as a
/// `locationBias`, client-side, bypassing our backend entirely — and because
/// the gym step sits inside onboarding it can fire before signup completes.
/// The behaviour is deliberate; the *precision* is capped.
///
/// Two decimal places is not an arbitrary round number. Apple's App Privacy
/// definitions separate Precise from Coarse Location at **three or more decimal
/// places**, so this cap is what keeps the transfer out of the precise-location
/// category by Apple's own wording rather than by argument. Raising
/// `biasDecimalPlaces` to 3 would silently flip a store declaration, which is
/// why it is pinned here rather than left as a constant nobody watches.
void main() {
  group('Places location bias precision (Truth Table L5 / ADR-017)', () {
    test('stays below Apple\'s three-decimal precise-location threshold', () {
      expect(PlacesService.biasDecimalPlaces, lessThan(3),
          reason: 'Apple defines Precise Location as three or more decimal '
              'places. At 3+ this transfer becomes a precise-location '
              'disclosure on both stores and the privacy policy, ToS, DPIA '
              'and both store sheets all need rewording — see ADR-017.');
    });

    test('rounds to exactly biasDecimalPlaces', () {
      // 46.056946 is a real Ljubljana-area latitude at full GPS resolution.
      expect(PlacesService.coarsenCoordinate(46.056946), 46.06);
      expect(PlacesService.coarsenCoordinate(14.505751), 14.51);
      expect(PlacesService.coarsenCoordinate(45.548123), 45.55);
    });

    test('keeps no more than biasDecimalPlaces for arbitrary coordinates', () {
      final factor = math.pow(10, PlacesService.biasDecimalPlaces);
      final rng = math.Random(20260905);

      for (var i = 0; i < 500; i++) {
        // Full lat/lng range, full double precision.
        final lat = rng.nextDouble() * 180 - 90;
        final lng = rng.nextDouble() * 360 - 180;

        for (final coarse in [
          PlacesService.coarsenCoordinate(lat),
          PlacesService.coarsenCoordinate(lng),
        ]) {
          final scaled = coarse * factor;
          expect((scaled - scaled.roundToDouble()).abs(), lessThan(1e-6),
              reason: '$coarse carries more than '
                  '${PlacesService.biasDecimalPlaces} decimal places');
        }
      }
    });

    test('moves a coordinate by less than the geohash cell it replaces', () {
      // The worst case is half a step, 0.005 deg. At 46 deg N that is ~556 m
      // north-south — well inside the 50 km bias radius it centres, so search
      // results do not move. Stated as an explicit bound so a future change to
      // biasDecimalPlaces has to confront the number.
      const maxErrorDegrees = 0.005;
      final rng = math.Random(1177);

      for (var i = 0; i < 500; i++) {
        final lat = rng.nextDouble() * 180 - 90;
        expect((PlacesService.coarsenCoordinate(lat) - lat).abs(),
            lessThanOrEqualTo(maxErrorDegrees + 1e-9));
      }
    });

    test('is stable — coarsening an already-coarse value changes nothing', () {
      const value = 46.06;
      expect(PlacesService.coarsenCoordinate(value), value);
      expect(
        PlacesService.coarsenCoordinate(
            PlacesService.coarsenCoordinate(46.056946)),
        PlacesService.coarsenCoordinate(46.056946),
      );
    });

    test('a device position reaches a request only through _locationBias', () {
      // 2026-10-15: the Safe Zone place search added a second request that
      // takes a position. Both go through _locationBias; a copy that skipped
      // coarsenCoordinate would send an exact position to Google and pass
      // every test above.
      final source =
          File('lib/src/core/places_service.dart').readAsStringSync();

      final start = source.indexOf('Map<String, Object> _locationBias(');
      expect(start, greaterThan(-1));
      final body = source.substring(start, source.indexOf('\n  }\n', start));
      expect(body, contains('coarsenCoordinate(latitude)'));
      expect(body, contains('coarsenCoordinate(longitude)'));

      expect(
          RegExp(r"'(latitude|longitude)':\s*(latitude|longitude)\b")
              .hasMatch(source),
          isFalse,
          reason: 'a raw position written straight into a request');
      for (final method in ['placeAutocomplete(', 'gymAutocomplete(']) {
        final at = source.indexOf('Future<List<PlacePrediction>> $method');
        expect(at, greaterThan(-1), reason: method);
        final end = source.indexOf('\n  }\n', at);
        expect(source.substring(at, end),
            contains('_locationBias(latitude, longitude)'),
            reason: method);
      }
    });

    test('handles negative coordinates symmetrically', () {
      expect(PlacesService.coarsenCoordinate(-46.056946), -46.06);
      expect(PlacesService.coarsenCoordinate(-0.004), -0.0);
      expect(PlacesService.coarsenCoordinate(-0.006), -0.01);
    });
  });
}
