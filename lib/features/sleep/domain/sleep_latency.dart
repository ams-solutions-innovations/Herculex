// How long the user takes to fall asleep, measured from their own nights.
// Pure Dart.

import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Newest nights read (heuristic).
const _latencyNights = 14;

/// Nights that recorded going to bed needed before the median is trusted
/// (heuristic).
const _latencyMinNights = 3;

/// A wait longer than this is the user lying awake or a source artefact, not
/// the time it takes to fall asleep (heuristic).
const _latencyMaxWaitMin = 90;

/// The answer stays inside this range (heuristic).
const _latencyFloorMin = 5;
const _latencyCeilingMin = 60;

/// Minutes from getting into bed to the first stretch of sleep, as the median
/// over the newest [_latencyNights] of [nights] (newest first).
///
/// A night counts only when the source recorded the time in bed as an awake
/// stretch at the start. A source that only reports sleep says nothing about
/// falling asleep, so such a night is skipped rather than read as zero.
/// With fewer than [_latencyMinNights] usable nights the answer is the
/// default, [SleepIntelligenceParams.outlookLatencyMin].
int fallAsleepMinutes(List<List<SleepSegment>> nights) {
  final waits = <double>[];
  for (final night in nights.take(_latencyNights)) {
    final wait = _waitMinutes(night);
    if (wait != null) waits.add(wait.toDouble());
  }
  if (waits.length < _latencyMinNights) {
    return SleepIntelligenceParams.outlookLatencyMin;
  }
  return median(waits).round().clamp(_latencyFloorMin, _latencyCeilingMin);
}

int? _waitMinutes(List<SleepSegment> night) {
  if (night.isEmpty) return null;
  final ordered = [...night]..sort((a, b) => a.from.compareTo(b.from));
  if (ordered.first.stage != SleepStage.awake) return null;
  for (final s in ordered) {
    if (s.stage == SleepStage.awake) continue;
    final wait = s.from.difference(ordered.first.from).inMinutes;
    return wait > _latencyMaxWaitMin ? null : wait;
  }
  return null;
}
