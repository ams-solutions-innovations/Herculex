import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';

/// What the user reads when Herculex AI could not write a usable reply.
const sleepCoachRetryMessage =
    "Herculex AI couldn't write this one. Try again.";

/// Most patterns and expected warnings sent: the strongest ones. The server
/// accepts at most twelve of any list.
const _maxPatterns = 8;
const _maxExpected = 3;
const _maxIds = 12;

/// The AI's words about one night: what it looked like, what to do tonight,
/// and what to try over the next days.
class SleepCoachReply {
  const SleepCoachReply({
    required this.summary,
    required this.tonight,
    required this.nextTime,
    this.basis = '',
  });

  final String summary;
  final List<String> tonight;
  final List<String> nextTime;

  /// The numbers the reply was written from ([SleepCoachService.basisOf]). A
  /// reply is only shown while the page still says the same.
  final String basis;
}

/// A reply could not be produced. [message] is ready to show.
class SleepCoachException implements Exception {
  const SleepCoachException(this.message, {this.retryable = true});

  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

final sleepCoachBackendProvider = Provider<SleepCoachBackend>((ref) {
  final backend = ref.watch(geminiBackendProvider);
  return backend is SleepCoachBackend
      ? backend as SleepCoachBackend
      : const UnconfiguredGeminiBackend();
});

final sleepCoachServiceProvider = Provider<SleepCoachService>(
  (ref) => SleepCoachService(ref.watch(sleepCoachBackendProvider)),
);

/// The last reply for each night, kept for the session so leaving the page
/// does not cost another request.
final sleepCoachReplyProvider = StateProvider.family<SleepCoachReply?, String>(
  (ref, dateIso) => null,
);

/// Asks Herculex AI to put the numbers of one night into words (spec §5).
///
/// Only aggregates leave the phone: no dates, no food names, no raw samples.
/// The server checks the reply against those numbers and the claim guard; the
/// same guard runs again here, because a reply that reaches the screen has to
/// pass on both sides.
class SleepCoachService {
  const SleepCoachService(this._backend);

  final SleepCoachBackend _backend;

  /// Whether there is anything to put into words: a recorded night, or an
  /// outlook for tonight.
  static bool hasEnoughToAsk(SleepIntelligenceReport report) =>
      report.night != null || report.outlook != null;

  Future<SleepCoachReply> ask(
    SleepIntelligenceReport report, {
    required double needHours,
  }) async {
    final Map<String, dynamic> raw;
    final facts = buildPayload(report, needHours: needHours);
    try {
      final (result, _) = await _backend.generateSleepCoach(facts: facts);
      raw = result;
    } on AiBackendException catch (error) {
      throw _failureFor(error);
    } on Object {
      throw const SleepCoachException(sleepCoachRetryMessage);
    }
    return _checked(raw, basis: jsonEncode(facts));
  }

  /// What a reply written now would be based on.
  static String basisOf(
    SleepIntelligenceReport report, {
    required double needHours,
  }) => jsonEncode(buildPayload(report, needHours: needHours));

  /// The closed contract the Edge Function accepts: ids, hh:mm and numbers.
  static Map<String, dynamic> buildPayload(
    SleepIntelligenceReport report, {
    required double needHours,
  }) {
    final night = report.night;
    final outlook = report.outlook;
    return {
      'need_h': _round(needHours),
      'slept_h': night == null ? null : _round(night.totalSleepMin / 60),
      'debt_h': _round(report.debt.debtHours),
      'strain': {
        'level': _id(report.strain.level.name),
        'systems': _ids(report.strain.systems.map((s) => s.name)),
        'contributors': _exposureIds(report.strain.possibleContributors),
      },
      'deviations': [
        for (final d in report.deviations)
          if (d.isOff && d.value != null && d.usualRange != null) _deviation(d),
      ],
      'hrv_trend': _id(report.hrv.status.name),
      'rhythm': {
        'sri': _roundOrNull(report.rhythm.sri),
        'bedtime_sd_min': _roundOrNull(report.rhythm.bedtimeSdMin),
        'weekend_shift_min': _roundOrNull(report.rhythm.weekendShiftMin),
      },
      'patterns': [
        for (final p in _strongest(report.patterns, _maxPatterns))
          {
            'exposure': _id(p.exposure.name),
            'outcome': _id(p.outcome.name),
            'n_with': p.nWith,
            'delta': _round(p.delta),
            'unit': _id(p.outcome.unit),
            'strength': _id(p.strength.name),
          },
      ],
      'yesterday': _exposureIds(report.dayBefore),
      'outlook': outlook == null
          ? null
          : {
              'expected': [
                for (final p in _strongest(outlook.expected, _maxExpected))
                  {
                    'exposure': _id(p.exposure.name),
                    'outcome': _id(p.outcome.name),
                    'delta': _round(p.delta),
                    'unit': _id(p.outcome.unit),
                  },
              ],
              'suggested_bedtime_hhmm': _clock(outlook.suggestedBedtime),
            },
    };
  }

  static Map<String, dynamic> _deviation(MetricDeviation d) {
    final range = d.usualRange!;
    return {
      'metric': _id(d.metric.name),
      'value': _round(_shown(d.metric, d.value!)),
      'usual_low': _round(_shown(d.metric, range.low)),
      'usual_high': _round(_shown(d.metric, range.high)),
      'status': _id(d.status.name),
    };
  }

  /// A metric in the unit it is written in: hours for total sleep,
  /// milliseconds for HRV (stored as ln-ms).
  static double _shown(SleepMetric metric, double value) => switch (metric) {
    SleepMetric.totalSleep => value / 60,
    SleepMetric.hrv => math.exp(value),
    _ => value,
  };

  static List<PersonalPattern> _strongest(
    List<PersonalPattern> patterns,
    int count,
  ) {
    final sorted = [...patterns]
      ..sort((a, b) => b.effectMads.abs().compareTo(a.effectMads.abs()));
    return sorted.take(count).toList();
  }

  static List<String> _exposureIds(Set<DayExposure> exposures) =>
      _ids(exposures.map((e) => e.name));

  static List<String> _ids(Iterable<String> names) =>
      ([for (final n in names) _id(n)]..sort()).take(_maxIds).toList();

  /// `lateCaffeine` → `late_caffeine`: the server only takes lowercase ids.
  static String _id(String name) =>
      name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  static num _round(double value) => (value * 10).round() / 10;

  static num? _roundOrNull(double? value) =>
      value == null ? null : _round(value);

  static String? _clock(DateTime? at) => at == null
      ? null
      : '${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')}';

  static SleepCoachException _failureFor(AiBackendException error) {
    switch (error.kind) {
      case AiFailureKind.quota:
      case AiFailureKind.authorization:
        return SleepCoachException(error.message, retryable: false);
      case AiFailureKind.timeout:
      case AiFailureKind.unavailable:
        return SleepCoachException(error.message);
      // A server that does not know this kind yet lands here too.
      case AiFailureKind.invalidInput:
      case AiFailureKind.invalidResponse:
      case AiFailureKind.configuration:
        return const SleepCoachException(sleepCoachRetryMessage);
    }
  }

  static SleepCoachReply _checked(
    Map<String, dynamic> raw, {
    required String basis,
  }) {
    final summary = raw['summary'];
    final tonight = _lines(raw['tonight'], min: 1);
    final nextTime = _lines(raw['next_time'], min: 0);
    if (summary is! String ||
        summary.trim().isEmpty ||
        tonight == null ||
        nextTime == null) {
      throw const SleepCoachException(sleepCoachRetryMessage);
    }
    final reply = SleepCoachReply(
      summary: summary.trim(),
      tonight: tonight,
      nextTime: nextTime,
      basis: basis,
    );
    if (SleepClaimGuard.firstViolation([
          reply.summary,
          ...reply.tonight,
          ...reply.nextTime,
        ]) !=
        null) {
      throw const SleepCoachException(sleepCoachRetryMessage);
    }
    return reply;
  }

  static List<String>? _lines(Object? value, {required int min}) {
    if (value is! List || value.length < min || value.length > 3) return null;
    final lines = <String>[];
    for (final item in value) {
      if (item is! String || item.trim().isEmpty) return null;
      lines.add(item.trim());
    }
    return lines;
  }
}
