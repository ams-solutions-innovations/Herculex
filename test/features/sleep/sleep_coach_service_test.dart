import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/data/sleep_coach_service.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/hrv_trend.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/domain/intelligence/strain_assessment.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';

import '../../support/sleep_report_fixture.dart';

typedef _Result = (Map<String, dynamic>, Map<String, dynamic>);

class _FakeBackend implements SleepCoachBackend {
  _FakeBackend(this._answer);

  final Future<_Result> Function(Map<String, dynamic> facts) _answer;
  final calls = <Map<String, dynamic>>[];

  @override
  Future<_Result> generateSleepCoach({required Map<String, dynamic> facts}) {
    calls.add(facts);
    return _answer(facts);
  }
}

const _goodReply = {
  'summary': 'You slept 6.2 h against 8 h.',
  'tonight': ['Aim for bed by 22:30.'],
  'next_time': <String>[],
};

_FakeBackend _replying(Map<String, dynamic> reply) =>
    _FakeBackend((_) async => (reply, <String, dynamic>{}));

const _pattern = PersonalPattern(
  exposure: DayExposure.lateCaffeine,
  outcome: PatternOutcome.sleepingHr,
  nWith: 8,
  nWithout: 40,
  medianWith: 58,
  medianWithout: 52,
  delta: 6,
  effectMads: 2.1,
  consistency: 0.75,
  nOnEffectSide: 6,
  pValue: 0.01,
  strength: PatternStrength.consistent,
);

SleepIntelligenceReport _report() => buildSleepReport(
  night: const NightFeatures(dateIso: '2026-12-09', totalSleepMin: 372),
  debtHours: 3.54,
  dayBefore: {DayExposure.alcohol, DayExposure.heavyDinner},
  patterns: const [_pattern],
  deviations: [
    const MetricDeviation(
      metric: SleepMetric.sleepingHr,
      status: DeviationStatus.high,
      value: 58.2,
      usualRange: (low: 50, high: 55),
    ),
    MetricDeviation(
      metric: SleepMetric.hrv,
      status: DeviationStatus.low,
      value: math.log(40),
      usualRange: (low: math.log(50), high: math.log(70)),
    ),
    const MetricDeviation(
      metric: SleepMetric.spo2,
      status: DeviationStatus.normal,
      value: 96,
      usualRange: (low: 95, high: 98),
    ),
    const MetricDeviation(
      metric: SleepMetric.respRate,
      status: DeviationStatus.calibrating,
    ),
  ],
  strain: const StrainAssessment(
    level: StrainLevel.strain,
    systems: {StrainSystem.cardiac},
    strainNightsInWindow: 1,
    drivers: [],
    possibleContributors: {DayExposure.lateCaffeine},
  ),
  hrv: const HrvTrend(status: HrvTrendStatus.belowRangeNarrowing, series: []),
  rhythm: const SleepRhythm(sri: 74.4, bedtimeSdMin: 48.2, weekendShiftMin: 70),
  outlook: TonightOutlook(
    exposuresToday: const {DayExposure.alcohol},
    expected: const [_pattern],
    research: const [],
    suggestedBedtime: DateTime(2026, 12, 10, 22, 30),
    debtHours: 3.54,
    suggestions: const [],
  ),
);

final _id = RegExp(r'^[a-z0-9_]{1,40}$');

void _expectClosedStrings(Object? node) {
  if (node is Map) {
    node.forEach((key, value) {
      expect(key, matches(_id), reason: 'key $key');
      _expectClosedStrings(value);
    });
  } else if (node is List) {
    node.forEach(_expectClosedStrings);
  } else if (node is String) {
    expect(node, anyOf(matches(_id), matches(RegExp(r'^\d{2}:\d{2}$'))));
  }
}

void main() {
  test('payload carries no dates or food names', () {
    final payload = SleepCoachService.buildPayload(_report(), needHours: 8);
    final text = jsonEncode(payload);

    expect(text, isNot(contains('2026')));
    expect(text, isNot(contains('Dinner')));
    expect(text, isNot(contains('dateIso')));
    // Every string is an id or a clock time: nothing free-form leaves the phone.
    _expectClosedStrings(payload);
    expect(payload['yesterday'], containsAll(['alcohol', 'heavy_dinner']));
  });

  test('payload holds rounded aggregates in readable units', () {
    final payload = SleepCoachService.buildPayload(_report(), needHours: 8);

    expect(payload['need_h'], 8);
    expect(payload['slept_h'], 6.2);
    expect(payload['debt_h'], 3.5);
    expect(payload['hrv_trend'], 'below_range_narrowing');
    expect(payload['strain'], {
      'level': 'strain',
      'systems': ['cardiac'],
      'contributors': ['late_caffeine'],
    });
    expect(payload['rhythm'], {
      'sri': 74.4,
      'bedtime_sd_min': 48.2,
      'weekend_shift_min': 70,
    });
    // Only metrics that moved away from the usual, HRV in ms not ln-ms.
    expect(payload['deviations'], [
      {
        'metric': 'sleeping_hr',
        'value': 58.2,
        'usual_low': 50,
        'usual_high': 55,
        'status': 'high',
      },
      {
        'metric': 'hrv',
        'value': 40,
        'usual_low': 50,
        'usual_high': 70,
        'status': 'low',
      },
    ]);
    expect(payload['patterns'], [
      {
        'exposure': 'late_caffeine',
        'outcome': 'sleeping_hr',
        'n_with': 8,
        'delta': 6,
        'unit': 'bpm',
        'strength': 'consistent',
      },
    ]);
    expect(payload['outlook'], {
      'expected': [
        {
          'exposure': 'late_caffeine',
          'outcome': 'sleeping_hr',
          'delta': 6,
          'unit': 'bpm',
        },
      ],
      'suggested_bedtime_hhmm': '22:30',
    });
  });

  test('a night without a record and no outlook still builds a payload', () {
    final payload = SleepCoachService.buildPayload(
      buildSleepReport(),
      needHours: 7.5,
    );

    expect(payload['slept_h'], isNull);
    expect(payload['outlook'], isNull);
    expect(payload['deviations'], isEmpty);
    expect(payload['hrv_trend'], 'insufficient');
  });

  test('a good reply comes back as words', () async {
    final backend = _replying(_goodReply);
    final reply = await SleepCoachService(backend).ask(_report(), needHours: 8);

    expect(reply.summary, 'You slept 6.2 h against 8 h.');
    expect(reply.tonight, ['Aim for bed by 22:30.']);
    expect(reply.nextTime, isEmpty);
    expect(backend.calls.single['need_h'], 8);
  });

  test('a guard violation becomes a retryable failure', () async {
    final backend = _replying({
      'summary': 'You have a sleep disorder.',
      'tonight': ['Go to bed earlier.'],
      'next_time': <String>[],
    });

    await expectLater(
      SleepCoachService(backend).ask(_report(), needHours: 8),
      throwsA(
        isA<SleepCoachException>()
            .having((e) => e.message, 'message', sleepCoachRetryMessage)
            .having((e) => e.retryable, 'retryable', true),
      ),
    );
  });

  test('a malformed reply becomes the same retryable failure', () async {
    for (final reply in <Map<String, dynamic>>[
      {
        'summary': '',
        'tonight': <String>['x'],
        'next_time': <String>[],
      },
      {'summary': 'ok', 'tonight': <String>[], 'next_time': <String>[]},
      {'summary': 'ok', 'tonight': 'x', 'next_time': <String>[]},
      {
        'summary': 'ok',
        'tonight': <Object>[1],
        'next_time': <String>[],
      },
      <String, dynamic>{},
    ]) {
      await expectLater(
        SleepCoachService(_replying(reply)).ask(_report(), needHours: 8),
        throwsA(
          isA<SleepCoachException>().having(
            (e) => e.message,
            'message',
            sleepCoachRetryMessage,
          ),
        ),
        reason: '$reply',
      );
    }
  });

  test('a server without the sleep_coach kind gives the same retry message, '
      'never a crash', () async {
    final backend = _FakeBackend(
      (_) async => throw const AiBackendException(
        AiFailureKind.invalidInput,
        'Unsupported Herculex AI analysis kind.',
      ),
    );

    await expectLater(
      SleepCoachService(backend).ask(_report(), needHours: 8),
      throwsA(
        isA<SleepCoachException>().having(
          (e) => e.message,
          'message',
          sleepCoachRetryMessage,
        ),
      ),
    );
  });

  test('an unconfigured backend or any other error is the retry message', () {
    final backend = _FakeBackend((_) async => throw StateError('boom'));

    expect(
      SleepCoachService(backend).ask(_report(), needHours: 8),
      throwsA(
        isA<SleepCoachException>().having(
          (e) => e.message,
          'message',
          sleepCoachRetryMessage,
        ),
      ),
    );
  });

  test('a spent quota keeps its own message, which is not retryable', () async {
    final backend = _FakeBackend(
      (_) async => throw const AiBackendException(
        AiFailureKind.quota,
        "Today's Sleep coach replies (5/day) are used up — try again tomorrow.",
      ),
    );

    await expectLater(
      SleepCoachService(backend).ask(_report(), needHours: 8),
      throwsA(
        isA<SleepCoachException>()
            .having(
              (e) => e.message,
              'message',
              contains('Sleep coach replies'),
            )
            .having((e) => e.retryable, 'retryable', false),
      ),
    );
  });

  test('a night without enough to say never calls the backend', () async {
    final backend = _replying(_goodReply);
    final report = buildSleepReport();

    expect(SleepCoachService.hasEnoughToAsk(report), isFalse);
    expect(SleepCoachService.hasEnoughToAsk(_report()), isTrue);
    expect(backend.calls, isEmpty);
  });
}
