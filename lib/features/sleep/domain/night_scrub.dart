// What the user is pointing at on the night: a moment dragged along the
// timeline, or a stage tapped in the tiles. Pure Dart.

import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// Where the user is pointing on the night, shared by the ring, the timeline
/// and the stage tiles.
sealed class NightFocus {
  const NightFocus();
}

/// A moment of the night, held while a finger is on the timeline.
final class ScrubFocus extends NightFocus {
  const ScrubFocus(this.at);

  final DateTime at;

  @override
  bool operator ==(Object other) => other is ScrubFocus && other.at == at;

  @override
  int get hashCode => at.hashCode;
}

/// A stage whose tile was tapped. [nonce] changes on every tap, so tapping
/// the same tile twice pulses twice.
final class StageFocus extends NightFocus {
  const StageFocus(this.stage, this.nonce);

  final SleepStage stage;
  final int nonce;

  @override
  bool operator ==(Object other) =>
      other is StageFocus && other.stage == stage && other.nonce == nonce;

  @override
  int get hashCode => Object.hash(stage, nonce);
}

/// The moment [fraction] of the way along [night], clamped to the night.
DateTime nightTimeAt(StagedNight night, double fraction) {
  final length = night.to.difference(night.from).inSeconds;
  return night.from.add(
    Duration(seconds: (length * fraction.clamp(0.0, 1.0)).round()),
  );
}

/// How far [at] is along [night], 0 at bedtime and 1 at wake-up.
double nightFractionOf(StagedNight night, DateTime at) {
  final length = night.to.difference(night.from).inSeconds;
  if (length <= 0) return 0;
  return (at.difference(night.from).inSeconds / length).clamp(0.0, 1.0);
}

/// The stretch of the night that [at] falls in, or null for a gap between
/// two recorded stretches.
SleepSegment? segmentAt(StagedNight night, DateTime at) {
  for (final s in night.segments) {
    if (!at.isBefore(s.from) && at.isBefore(s.to)) return s;
  }
  return null;
}
