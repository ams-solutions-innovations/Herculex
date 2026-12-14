// The two or three things worth pointing at on a night's timeline. Pure Dart.

import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// A deep stretch shorter than this is not worth a note (heuristic).
const _minDeepBlockMin = 10;

/// REM under this in the second half is not worth a note (heuristic).
const _minLateRemMin = 20;

/// One stretch awake this long is no longer a short wake-up (heuristic).
const _longAwakeMin = 20;

enum NightNoteKind { deepBlock, lateRem, wakeUps }

class NightNote {
  const NightNote({required this.kind, required this.at, required this.text});

  final NightNoteKind kind;

  /// Where on the timeline the note points.
  final DateTime at;
  final String text;
}

int _minutes(SleepSegment s) => s.to.difference(s.from).inMinutes;

DateTime _middle(SleepSegment s) =>
    s.from.add(Duration(seconds: s.to.difference(s.from).inSeconds ~/ 2));

/// The times awake between falling asleep and the final wake-up.
List<SleepSegment> awakenings(List<SleepSegment> segments) {
  final joined = joinStages(segments);
  final first = joined.indexWhere((s) => s.stage != SleepStage.awake);
  final last = joined.lastIndexWhere((s) => s.stage != SleepStage.awake);
  if (first < 0) return const [];
  return [
    for (final s in joined.sublist(first, last + 1))
      if (s.stage == SleepStage.awake && _minutes(s) >= 1) s,
  ];
}

/// In the order they happened. Empty without stages.
List<NightNote> nightNotes(List<SleepSegment> segments) {
  if (segments.isEmpty) return const [];
  final joined = joinStages(segments);
  final from = joined.first.from;
  final half = from.add(
    Duration(seconds: joined.last.to.difference(from).inSeconds ~/ 2),
  );
  final notes = <NightNote>[
    ?_deepBlock(joined, half),
    ?_lateRem(joined, half),
    ?_wakeUps(joined),
  ];
  return notes..sort((a, b) => a.at.compareTo(b.at));
}

SleepSegment? _longest(Iterable<SleepSegment> segments) => segments.isEmpty
    ? null
    : segments.reduce((a, b) => _minutes(b) > _minutes(a) ? b : a);

NightNote? _deepBlock(List<SleepSegment> segments, DateTime half) {
  final block = _longest(segments.where((s) => s.stage == SleepStage.deep));
  if (block == null || _minutes(block) < _minDeepBlockMin) return null;
  final at = _middle(block);
  final when = at.isBefore(half)
      ? 'early in the night'
      : 'in the second half of the night';
  return NightNote(
    kind: NightNoteKind.deepBlock,
    at: at,
    text:
        'Your longest deep stretch was ${formatSleepMinutes(_minutes(block))}, '
        '$when.',
  );
}

NightNote? _lateRem(List<SleepSegment> segments, DateTime half) {
  var early = 0;
  var late = 0;
  final lateBlocks = <SleepSegment>[];
  for (final s in segments) {
    if (s.stage != SleepStage.rem) continue;
    if (_middle(s).isBefore(half)) {
      early += _minutes(s);
    } else {
      late += _minutes(s);
      lateBlocks.add(s);
    }
  }
  if (late < _minLateRemMin || late <= early) return null;
  return NightNote(
    kind: NightNoteKind.lateRem,
    at: _middle(_longest(lateBlocks)!),
    text:
        'REM grew toward morning: ${formatSleepMinutes(late)} of it came in '
        'the second half.',
  );
}

NightNote? _wakeUps(List<SleepSegment> segments) {
  final awake = awakenings(segments);
  if (awake.isEmpty) return null;
  final total = awake.fold(0, (sum, s) => sum + _minutes(s));
  final longest = _longest(awake)!;
  final long = _minutes(longest) >= _longAwakeMin;
  final String text;
  if (long) {
    text =
        'You were awake for ${formatSleepMinutes(_minutes(longest))} in one '
        'go.';
  } else if (awake.length == 1) {
    text = 'One short wake-up, ${formatSleepMinutes(total)}.';
  } else {
    text =
        '${awake.length} short wake-ups, ${formatSleepMinutes(total)} in all.';
  }
  return NightNote(
    kind: NightNoteKind.wakeUps,
    at: _middle(longest),
    text: text,
  );
}
