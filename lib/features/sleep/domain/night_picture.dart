// What a night's data allows the page to draw, and the stretches of one stage
// in it. Pure Dart.

import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// A night by how much is known about it. Nothing here guesses: a night
/// without recorded stages is never drawn with made-up ones.
sealed class NightPicture {
  const NightPicture();
}

/// The source recorded stages: the ring and the timeline can show them.
final class StagedNight extends NightPicture {
  const StagedNight({
    required this.from,
    required this.to,
    required this.segments,
  });

  final DateTime from;
  final DateTime to;

  /// In time order, with neighbouring stretches of one stage joined.
  final List<SleepSegment> segments;
}

/// Bedtime and wake time are known, the stages are not.
final class TimedNight extends NightPicture {
  const TimedNight({required this.from, required this.to});

  final DateTime from;
  final DateTime to;
}

/// Only the hours slept are known, as for a night logged by hand.
final class UntimedNight extends NightPicture {
  const UntimedNight();
}

/// Two stretches of one stage this close together are one stretch.
const _joinGap = Duration(minutes: 1);

List<SleepSegment> joinStages(List<SleepSegment> segments) {
  final joined = <SleepSegment>[];
  for (final s in segments) {
    final last = joined.isEmpty ? null : joined.last;
    if (last != null &&
        last.stage == s.stage &&
        s.from.difference(last.to) <= _joinGap) {
      joined.last = (stage: s.stage, from: last.from, to: s.to);
    } else {
      joined.add(s);
    }
  }
  return joined;
}

NightPicture nightPictureFor(SleepRecord record, List<SleepSegment> segments) {
  final bed = record.bedtime;
  final wake = record.wakeTime;
  if (segments.isNotEmpty) {
    final sorted = [...segments]..sort((a, b) => a.from.compareTo(b.from));
    final first = sorted.first.from;
    final last = sorted.last.to;
    return StagedNight(
      from: bed != null && bed.isBefore(first) ? bed : first,
      to: wake != null && wake.isAfter(last) ? wake : last,
      segments: joinStages(sorted),
    );
  }
  if (bed != null && wake != null && wake.isAfter(bed)) {
    return TimedNight(from: bed, to: wake);
  }
  return const UntimedNight();
}
