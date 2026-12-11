import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/health/domain/night_biometrics.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

import 'fixtures.dart';

NightFeatures _withVitals(
  NightFeatures n,
  NightBiometrics Function(NightBiometrics) f,
) => NightFeatures(
  dateIso: n.dateIso,
  isManual: n.isManual,
  totalSleepMin: n.totalSleepMin,
  bedtime: n.bedtime,
  wakeTime: n.wakeTime,
  awakeMin: n.awakeMin,
  deepMin: n.deepMin,
  remMin: n.remMin,
  lightMin: n.lightMin,
  vitals: n.vitals == null ? null : f(n.vitals!),
);

NightBiometrics _hr(NightBiometrics v, {double? bpm, String? source}) =>
    NightBiometrics(
      dateIso: v.dateIso,
      source: source ?? v.source,
      hrvSource: v.hrvSource,
      respSource: v.respSource,
      spo2Source: v.spo2Source,
      tempSource: v.tempSource,
      sleepingHrBpm: bpm ?? v.sleepingHrBpm,
      lowestHrBpm: v.lowestHrBpm,
      hrSamples: v.hrSamples,
      hrvMs: v.hrvMs,
      hrvMethod: v.hrvMethod,
      hrvSamples: v.hrvSamples,
      respRateRpm: v.respRateRpm,
      respSamples: v.respSamples,
      spo2Pct: v.spo2Pct,
      spo2Samples: v.spo2Samples,
      tempC: v.tempC,
      tempKind: v.tempKind,
      tempSamples: v.tempSamples,
    );

MetricDeviation _of(List<MetricDeviation> all, SleepMetric m) =>
    all.firstWhere((d) => d.metric == m);

void main() {
  const tonightIso = '2026-12-08';
  const earlierEndIso = '2026-12-07';

  NightFeatures tonightLike({
    String source = 'watch',
    HrvMethod method = HrvMethod.sdnn,
  }) => syntheticNights(
    count: 1,
    endIso: tonightIso,
    seed: 99,
    source: source,
    method: method,
  ).single;

  group('joinNights', () {
    test('orders by date and attaches vitals by date', () {
      final records = [
        const SleepRecord(dateIso: '2026-12-08', totalHours: 7.5),
        const SleepRecord(dateIso: '2026-12-06', totalHours: 6),
      ];
      const v = NightBiometrics(
        dateIso: '2026-12-08',
        sleepingHrBpm: 51,
        hrSamples: 10,
      );
      final nights = joinNights(records, {'2026-12-08': v});
      expect(nights.map((n) => n.dateIso), ['2026-12-06', '2026-12-08']);
      expect(nights[0].vitals, isNull);
      expect(nights[1].vitals, v);
      expect(nights[1].totalSleepMin, 450);
    });

    test('a manual night gets no vitals, even when some are stored', () {
      final records = [
        const SleepRecord(dateIso: '2026-12-08', totalHours: 7, isManual: true),
      ];
      const v = NightBiometrics(
        dateIso: '2026-12-08',
        sleepingHrBpm: 51,
        hrSamples: 10,
      );
      final nights = joinNights(records, {'2026-12-08': v});
      expect(nights.single.isManual, isTrue);
      expect(nights.single.vitals, isNull);
    });

    test('stage minutes carry over', () {
      final records = [
        SleepRecord.fromHours(
          dateIso: '2026-12-08',
          totalHours: 7.5,
          deepHours: 1,
          remHours: 1.5,
          lightHours: 5,
          awakeHours: 0.5,
          bedtime: DateTime(2026, 12, 7, 23),
          wakeTime: DateTime(2026, 12, 8, 7),
        ),
      ];
      final n = joinNights(records, const {}).single;
      expect(n.deepMin, 60);
      expect(n.remMin, 90);
      expect(n.lightMin, 300);
      expect(n.awakeMin, 30);
      expect(n.midpointMinute, 3 * 60);
    });

    test('lnHrv is the natural log of the HRV, null without one', () {
      final n = tonightLike();
      expect(n.lnHrv, isNotNull);
      expect(n.valueOf(SleepMetric.hrv), n.lnHrv);
      expect(
        const NightFeatures(dateIso: 'x', totalSleepMin: 400).lnHrv,
        isNull,
      );
    });
  });

  group('deviationsFor', () {
    test('needs 14 earlier nights before judging a metric', () {
      final earlier = syntheticNights(count: 13, endIso: earlierEndIso);
      final d = _of(
        deviationsFor(tonightLike(), earlier),
        SleepMetric.sleepingHr,
      );
      expect(d.status, DeviationStatus.calibrating);
      expect(d.nightsUntilReady, 1);
      expect(d.baseline, isNull);
      expect(d.z, isNull);
    });

    test('14 earlier nights are enough', () {
      final earlier = syntheticNights(count: 14, endIso: earlierEndIso);
      final d = _of(
        deviationsFor(tonightLike(), earlier),
        SleepMetric.sleepingHr,
      );
      expect(d.status, isNot(DeviationStatus.calibrating));
      expect(d.nightsUntilReady, 0);
      expect(d.baseline!.n, 14);
    });

    test('sleeping heart rate well above usual is high', () {
      final earlier = syntheticNights(count: 28, endIso: earlierEndIso);
      final tonight = _withVitals(tonightLike(), (v) => _hr(v, bpm: 62));
      final d = _of(deviationsFor(tonight, earlier), SleepMetric.sleepingHr);
      expect(d.status, DeviationStatus.high);
      expect(d.z, greaterThan(SleepIntelligenceParams.deviationZ));
      expect(d.usualRange!.low, lessThan(52));
      expect(d.usualRange!.high, greaterThan(52));
      expect(d.usualRange!.high, lessThan(62));
    });

    test('a heart rate below usual is low, one near it is normal', () {
      final earlier = syntheticNights(count: 28, endIso: earlierEndIso);
      final low = _withVitals(tonightLike(), (v) => _hr(v, bpm: 44));
      final mid = _withVitals(tonightLike(), (v) => _hr(v, bpm: 52));
      expect(
        _of(deviationsFor(low, earlier), SleepMetric.sleepingHr).status,
        DeviationStatus.low,
      );
      expect(
        _of(deviationsFor(mid, earlier), SleepMetric.sleepingHr).status,
        DeviationStatus.normal,
      );
    });

    test('only the newest 28 earlier nights count', () {
      final old = syntheticNights(count: 12, endIso: '2026-10-31', hrMean: 90);
      final recent = syntheticNights(count: 28, endIso: earlierEndIso);
      final d = _of(
        deviationsFor(tonightLike(), [...old, ...recent]),
        SleepMetric.sleepingHr,
      );
      expect(d.baseline!.n, SleepIntelligenceParams.baselineNights);
      expect(d.baseline!.median, closeTo(52, 1.5));
    });

    test('nights from tonight onward are not history', () {
      final earlier = syntheticNights(count: 28, endIso: tonightIso);
      final d = _of(
        deviationsFor(tonightLike(), earlier),
        SleepMetric.sleepingHr,
      );
      expect(d.baseline!.n, 27);
    });

    test('a new device starts its own baseline', () {
      final earlier = syntheticNights(
        count: 28,
        endIso: earlierEndIso,
        source: 'watchA',
      );
      final tonight = tonightLike(source: 'ringB');
      final all = deviationsFor(tonight, earlier);
      expect(
        _of(all, SleepMetric.sleepingHr).status,
        DeviationStatus.calibrating,
      );
      expect(_of(all, SleepMetric.sleepingHr).nightsUntilReady, 14);
      expect(_of(all, SleepMetric.hrv).status, DeviationStatus.calibrating);
      expect(
        _of(all, SleepMetric.respRate).status,
        DeviationStatus.calibrating,
      );
      expect(_of(all, SleepMetric.spo2).status, DeviationStatus.calibrating);
      expect(
        _of(all, SleepMetric.temperature).status,
        DeviationStatus.calibrating,
      );
      // Duration does not depend on the device.
      expect(
        _of(all, SleepMetric.totalSleep).status,
        isNot(DeviationStatus.calibrating),
      );
    });

    test('each signal is compared device by device on its own', () {
      final earlier = syntheticNights(
        count: 28,
        endIso: earlierEndIso,
        source: 'watch',
      );
      // Only the heart-rate source changes tonight.
      final tonight = _withVitals(tonightLike(), (v) => _hr(v, source: 'ring'));
      final all = deviationsFor(tonight, earlier);
      expect(
        _of(all, SleepMetric.sleepingHr).status,
        DeviationStatus.calibrating,
      );
      expect(
        _of(all, SleepMetric.hrv).status,
        isNot(DeviationStatus.calibrating),
      );
    });

    test('sdnn and rmssd never share a baseline', () {
      final earlier = syntheticNights(count: 28, endIso: earlierEndIso);
      final tonight = tonightLike(method: HrvMethod.rmssd);
      final hrv = _of(deviationsFor(tonight, earlier), SleepMetric.hrv);
      expect(hrv.status, DeviationStatus.calibrating);
      expect(hrv.nightsUntilReady, 14);
    });

    test('a missing value is missing, not normal', () {
      final earlier = syntheticNights(count: 28, endIso: earlierEndIso);
      const bare = NightFeatures(dateIso: tonightIso, totalSleepMin: 450);
      final all = deviationsFor(bare, earlier);
      expect(_of(all, SleepMetric.sleepingHr).status, DeviationStatus.missing);
      expect(_of(all, SleepMetric.hrv).status, DeviationStatus.missing);
      expect(
        _of(all, SleepMetric.totalSleep).status,
        isNot(DeviationStatus.missing),
      );
      expect(_of(all, SleepMetric.sleepingHr).z, isNull);
    });

    test('a manual night is judged on duration only', () {
      final earlier = syntheticNights(count: 28, endIso: earlierEndIso);
      const manual = NightFeatures(
        dateIso: tonightIso,
        isManual: true,
        totalSleepMin: 300,
        awakeMin: 20,
      );
      final all = deviationsFor(manual, earlier);
      expect(_of(all, SleepMetric.totalSleep).status, DeviationStatus.low);
      for (final m in SleepMetric.values.where(
        (m) => m != SleepMetric.totalSleep,
      )) {
        expect(_of(all, m).status, DeviationStatus.missing, reason: '$m');
      }
    });

    test('a manual earlier night counts for duration and nothing else', () {
      final base = syntheticNights(count: 14, endIso: '2026-11-23');
      final manual = [
        for (var i = 0; i < 14; i++)
          NightFeatures(
            dateIso: isoOf(DateTime(2026, 11, 24 + i)),
            isManual: true,
            totalSleepMin: 450,
          ),
      ];
      final all = deviationsFor(tonightLike(), [...base, ...manual]);
      expect(_of(all, SleepMetric.totalSleep).baseline!.n, 28);
      expect(_of(all, SleepMetric.sleepingHr).baseline!.n, 14);
    });

    test('unwell nights are left out of the baseline', () {
      final calm = syntheticNights(count: 14, endIso: '2026-11-23');
      final unwell = syntheticNights(
        count: 14,
        endIso: earlierEndIso,
        hrMean: 80,
      );
      final tonight = tonightLike();
      final excluded = {for (final n in unwell) n.dateIso};

      final withExclusion = _of(
        deviationsFor(tonight, [...calm, ...unwell], excludeDates: excluded),
        SleepMetric.sleepingHr,
      );
      expect(withExclusion.baseline!.n, 14);
      expect(withExclusion.baseline!.median, closeTo(52, 1.5));
      expect(withExclusion.status, DeviationStatus.normal);

      final without = _of(
        deviationsFor(tonight, [...calm, ...unwell]),
        SleepMetric.sleepingHr,
      );
      expect(without.baseline!.n, 28);
      expect(without.baseline!.median, greaterThan(60));
    });

    test('too many unwell nights put the metric back in calibration', () {
      final earlier = syntheticNights(count: 20, endIso: earlierEndIso);
      final excluded = {for (final n in earlier.take(10)) n.dateIso};
      final d = _of(
        deviationsFor(tonightLike(), earlier, excludeDates: excluded),
        SleepMetric.sleepingHr,
      );
      expect(d.status, DeviationStatus.calibrating);
      expect(d.nightsUntilReady, 4);
    });
  });
}
