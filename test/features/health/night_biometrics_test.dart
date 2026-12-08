import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';

const _date = '2026-12-02';
final _bed = DateTime(2026, 12, 1, 23);
final _wake = DateTime(2026, 12, 2, 7);

/// A time in the night of 1 to 2 December.
DateTime _at(int hour, [int minute = 0]) =>
    DateTime(2026, 12, hour >= 12 ? 1 : 2, hour, minute);

BiometricSample _sample(
  BiometricKind kind,
  DateTime from,
  double value, {
  String source = 'watch',
  DateTime? to,
}) => (from: from, to: to ?? from, kind: kind, value: value, source: source);

BiometricSample _hr(DateTime from, double value, {String source = 'watch'}) =>
    _sample(BiometricKind.heartRate, from, value, source: source);

NightBiometrics _night(Iterable<BiometricSample> samples) =>
    nightBiometricsFrom(
      dateIso: _date,
      bedtime: _bed,
      wakeTime: _wake,
      samples: samples,
    );

NightBiometrics _fromTemp(double value) =>
    _night([_sample(BiometricKind.skinTemperature, _at(2), value)]);

void main() {
  test('heart rate uses only samples between bedtime and wake time', () {
    final n = _night([
      _hr(_at(22, 50), 90),
      _hr(_at(23, 30), 50),
      _hr(_at(2), 52),
      _hr(_at(5), 54),
      _hr(_at(7, 5), 95),
    ]);

    expect(n.dateIso, _date);
    expect(n.sleepingHrBpm, 52.0);
    expect(n.hrSamples, 3);
    expect(n.source, 'watch');
    expect(n.isEmpty, isFalse);
  });

  test('a heart rate at bedtime counts and one at wake time does not', () {
    final n = _night([_hr(_bed, 50), _hr(_wake, 90)]);

    expect(n.sleepingHrBpm, 50.0);
    expect(n.hrSamples, 1);
  });

  test('lowest heart rate is the lowest 30-minute rolling mean', () {
    final n = _night([
      for (var i = 0; i < 12; i++) _hr(_at(0, i * 5), i < 6 ? 60 : 48),
    ]);

    expect(n.lowestHrBpm, 48.0);
    expect(n.sleepingHrBpm, 54.0);
  });

  test('lowest heart rate needs three samples within 30 minutes', () {
    final n = _night([
      _hr(_at(0), 50),
      _hr(_at(0, 10), 52),
      _hr(_at(0, 30), 48),
    ]);

    expect(n.lowestHrBpm, isNull);
    expect(n.sleepingHrBpm, 50.0);
  });

  test('a rolling window takes every sample at its start time', () {
    final n = _night([
      _hr(_at(0), 80),
      _hr(_at(0), 40),
      _hr(_at(0, 10), 40),
      _hr(_at(0, 20), 40),
    ]);

    expect(n.lowestHrBpm, 50.0);
  });

  test('hrv keeps its method and the source with most samples', () {
    final n = _night([
      _sample(BiometricKind.hrvSdnn, _at(1), 40),
      _sample(BiometricKind.hrvSdnn, _at(3), 80, source: 'ring'),
      _sample(BiometricKind.hrvSdnn, _at(4), 50),
    ]);

    expect(n.hrvMs, 45.0);
    expect(n.hrvMethod, HrvMethod.sdnn);
    expect(n.hrvSource, 'watch');
    expect(n.hrvSamples, 2);
    expect(n.source, isNull);
  });

  test('hrv within 30 minutes after waking counts, later does not', () {
    final n = _night([
      _sample(BiometricKind.hrvRmssd, _at(7, 20), 60),
      _sample(BiometricKind.hrvRmssd, _at(7, 45), 20),
    ]);

    expect(n.hrvMs, 60.0);
    expect(n.hrvMethod, HrvMethod.rmssd);
    expect(n.hrvSamples, 1);
  });

  test('other vitals overlapping the 30-minute margins count', () {
    const kind = BiometricKind.respiratoryRate;
    final n = _night([
      _sample(kind, _at(22), 16, to: _at(22, 45)),
      _sample(kind, _at(22, 30), 14),
      _sample(kind, _at(22), 40, to: _at(22, 30)),
      _sample(kind, _at(7, 30), 30),
    ]);

    expect(n.respRateRpm, 15.0);
    expect(n.respSamples, 2);
  });

  test('sources with equal counts resolve to the first in text order', () {
    final samples = [
      for (final kind in [
        BiometricKind.heartRate,
        BiometricKind.hrvSdnn,
        BiometricKind.respiratoryRate,
        BiometricKind.bloodOxygen,
        BiometricKind.skinTemperature,
      ]) ...[
        _sample(kind, _at(1), 60, source: 'b|ring'),
        _sample(kind, _at(2), 50, source: 'a|watch'),
      ],
    ];

    for (final order in [samples, samples.reversed]) {
      final n = _night(order);
      expect(n.source, 'a|watch');
      expect(n.sleepingHrBpm, 50.0);
      expect(n.hrvSource, 'a|watch');
      expect(n.hrvMs, 50.0);
      expect(n.respSource, 'a|watch');
      expect(n.respRateRpm, 50.0);
      expect(n.spo2Source, 'a|watch');
      expect(n.spo2Pct, 50.0);
      expect(n.tempSource, 'a|watch');
      expect(n.tempC, 50.0);
    }
  });

  test('breathing, oxygen and temperature record their own device', () {
    final n = _night([
      _hr(_at(1), 52, source: 'a|watch'),
      _sample(BiometricKind.respiratoryRate, _at(1), 18, source: 'a|watch'),
      _sample(BiometricKind.respiratoryRate, _at(2), 14, source: 'b|ring'),
      _sample(BiometricKind.respiratoryRate, _at(3), 15, source: 'b|ring'),
      _sample(BiometricKind.bloodOxygen, _at(2), 96, source: 'c|oximeter'),
      _sample(BiometricKind.wristTemperature, _at(2), 34.2, source: 'd|band'),
    ]);

    expect(n.source, 'a|watch');
    expect(n.respSource, 'b|ring');
    expect(n.respRateRpm, 14.5);
    expect(n.spo2Source, 'c|oximeter');
    expect(n.tempSource, 'd|band');
  });

  test('a night without heart rate still records the other devices', () {
    final n = _night([
      _sample(BiometricKind.respiratoryRate, _at(2), 14, source: 'b|ring'),
      _sample(BiometricKind.bloodOxygen, _at(2), 0.96, source: 'c|oximeter'),
      _sample(BiometricKind.skinTemperature, _at(2), -0.3, source: 'd|band'),
    ]);

    expect(n.source, isNull);
    expect(n.hrvSource, isNull);
    expect(n.respSource, 'b|ring');
    expect(n.spo2Source, 'c|oximeter');
    expect(n.tempSource, 'd|band');
    expect(n.isEmpty, isFalse);
  });

  test('nights that differ only in a device are not equal', () {
    NightBiometrics from({
      String resp = 'watch',
      String spo2 = 'watch',
      String temp = 'watch',
    }) => NightBiometrics(
      dateIso: _date,
      respSource: resp,
      spo2Source: spo2,
      tempSource: temp,
    );

    expect(from(), from());
    expect(from().hashCode, from().hashCode);
    expect(from(resp: 'ring'), isNot(from()));
    expect(from(spo2: 'ring'), isNot(from()));
    expect(from(temp: 'ring'), isNot(from()));
  });

  test('sdnn and rmssd are never averaged together', () {
    final more = _night([
      _sample(BiometricKind.hrvSdnn, _at(1), 90),
      _sample(BiometricKind.hrvRmssd, _at(2), 30),
      _sample(BiometricKind.hrvRmssd, _at(3), 40),
    ]);
    expect(more.hrvMethod, HrvMethod.rmssd);
    expect(more.hrvMs, 35.0);
    expect(more.hrvSamples, 2);

    final tied = _night([
      _sample(BiometricKind.hrvRmssd, _at(2), 30),
      _sample(BiometricKind.hrvSdnn, _at(1), 90),
    ]);
    expect(tied.hrvMethod, HrvMethod.sdnn);
    expect(tied.hrvMs, 90.0);
  });

  test('blood oxygen given as a fraction becomes a percentage', () {
    final n = _night([
      _sample(BiometricKind.bloodOxygen, _at(1), 0.95),
      _sample(BiometricKind.bloodOxygen, _at(2), 0.97),
      _sample(BiometricKind.bloodOxygen, _at(3), 0.89),
    ]);

    expect(n.spo2Pct, closeTo(93.67, 0.01));
    expect(n.spo2MinPct, 89.0);
    expect(n.spo2Low90Count, 1);
    expect(n.spo2Samples, 3);
  });

  test('blood oxygen already in percent stays, and 90 is not low', () {
    final n = _night([
      _sample(BiometricKind.bloodOxygen, _at(1), 90),
      _sample(BiometricKind.bloodOxygen, _at(2), 96),
    ]);

    expect(n.spo2Pct, 93.0);
    expect(n.spo2MinPct, 90.0);
    expect(n.spo2Low90Count, 0);
  });

  test('skin temperature below 25 degrees is a delta', () {
    expect(_fromTemp(-0.3).tempKind, TempKind.delta);
    expect(_fromTemp(34.1).tempKind, TempKind.absolute);
    expect(_fromTemp(25).tempKind, TempKind.absolute);
    expect(_fromTemp(0).tempKind, TempKind.delta);
    expect(_fromTemp(-0.3).tempC, -0.3);
    expect(_fromTemp(-0.3).tempSamples, 1);
  });

  test('absolute and delta temperatures are never averaged together', () {
    const kind = BiometricKind.wristTemperature;
    final more = _night([
      _sample(kind, _at(1), 34.0),
      _sample(kind, _at(2), -0.2),
      _sample(kind, _at(3), -0.4),
    ]);
    expect(more.tempKind, TempKind.delta);
    expect(more.tempC, closeTo(-0.3, 1e-9));
    expect(more.tempSamples, 2);

    final tied = _night([
      _sample(kind, _at(1), -0.2),
      _sample(kind, _at(2), 34.0),
    ]);
    expect(tied.tempKind, TempKind.absolute);
    expect(tied.tempC, 34.0);
    expect(tied.tempSamples, 1);
  });

  test('readings that cannot be real are left out', () {
    final n = _night([
      _hr(_at(1), 0),
      _hr(_at(2), double.nan),
      _hr(_at(3), 52),
      _sample(BiometricKind.hrvSdnn, _at(1), 0),
      _sample(BiometricKind.bloodOxygen, _at(1), 0),
      _sample(BiometricKind.wristTemperature, _at(1), double.infinity),
    ]);

    expect(n.sleepingHrBpm, 52.0);
    expect(n.hrSamples, 1);
    expect(n.hrvMs, isNull);
    expect(n.spo2Samples, 0);
    expect(n.tempSamples, 0);
  });

  test('a night without samples is empty', () {
    final n = _night(const []);

    expect(n.isEmpty, isTrue);
    expect([
      n.source,
      n.hrvSource,
      n.respSource,
      n.spo2Source,
      n.tempSource,
    ], everyElement(isNull));
    expect(n, const NightBiometrics(dateIso: _date));
  });

  test('the same readings in any order give equal nights', () {
    final samples = [
      _hr(_at(0), 51.3),
      _hr(_at(0, 5), 49.9),
      _hr(_at(0, 10), 50.2),
      _sample(BiometricKind.hrvSdnn, _at(1), 41.7),
      _sample(BiometricKind.respiratoryRate, _at(2), 14.1),
      _sample(BiometricKind.bloodOxygen, _at(3), 0.96),
      _sample(BiometricKind.wristTemperature, _at(4), 34.6),
    ];

    final forward = _night(samples);
    final backward = _night(samples.reversed);

    expect(backward, forward);
    expect(backward.hashCode, forward.hashCode);
    expect(forward, isNot(_night(samples.skip(1))));
  });
}
