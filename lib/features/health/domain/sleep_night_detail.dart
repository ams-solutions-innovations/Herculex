import 'package:herculex/features/health/domain/sleep_nights.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// One raw sleep sample. [stage] is null when the source only says "asleep".
typedef SleepSample = ({
  DateTime from,
  DateTime to,
  SleepStage? stage,
  String source,
});

/// A stretch of one stage within a night.
typedef SleepSegment = ({SleepStage stage, DateTime from, DateTime to});

/// A gap in sleep up to this long is an awakening within the night; a longer
/// one ends it.
const sleepSessionGap = Duration(minutes: 90);

/// When one night's main sleep began and ended, and its stages.
class SleepNightDetail {
  const SleepNightDetail({
    required this.bedtime,
    required this.wakeTime,
    this.segments = const [],
  });

  /// Falling asleep, and the final wake-up. Naps are not included.
  final DateTime bedtime;
  final DateTime wakeTime;

  /// In time order, never overlapping. Empty when nothing recorded stages.
  final List<SleepSegment> segments;

  /// Hours spent in [stage], or null when the night has no stages.
  double? hoursOf(SleepStage stage) {
    if (segments.isEmpty) return null;
    var minutes = 0;
    for (final s in segments) {
      if (s.stage == stage) minutes += s.to.difference(s.from).inMinutes;
    }
    return minutes / 60.0;
  }
}

class _Session {
  _Session(this.from, this.to) : asleep = to.difference(from);

  final DateTime from;
  DateTime to;
  Duration asleep;
}

/// The main sleep of each day (`yyyy-MM-dd`, local), keyed like
/// [sleepHoursByNight].
Map<String, SleepNightDetail> sleepNightDetails(Iterable<SleepSample> samples) {
  final all = [
    for (final s in samples)
      if (s.to.isAfter(s.from)) s,
  ]..sort((a, b) => a.from.compareTo(b.from));

  final sessions = <_Session>[];
  for (final s in all) {
    if (s.stage == SleepStage.awake) continue;
    final last = sessions.isEmpty ? null : sessions.last;
    if (last == null || s.from.isAfter(last.to.add(sleepSessionGap))) {
      sessions.add(_Session(s.from, s.to));
    } else if (s.to.isAfter(last.to)) {
      // Only what no earlier sample already covered.
      last.asleep += s.to.difference(
        s.from.isAfter(last.to) ? s.from : last.to,
      );
      last.to = s.to;
    }
  }

  final main = <String, _Session>{};
  for (final session in sessions) {
    final day = sleepDayOf(session.to);
    final longest = main[day];
    if (longest == null || session.asleep > longest.asleep) {
      main[day] = session;
    }
  }

  return {
    for (final MapEntry(key: day, value: session) in main.entries)
      day: SleepNightDetail(
        bedtime: session.from,
        wakeTime: session.to,
        segments: _segments(all, session),
      ),
  };
}

/// The stages within [session] from whichever source staged the most sleep:
/// two devices disagree minute by minute, so they are not mixed.
List<SleepSegment> _segments(List<SleepSample> all, _Session session) {
  final bySource = <String, List<SleepSegment>>{};
  final staged = <String, Duration>{};
  for (final s in all) {
    final stage = s.stage;
    if (stage == null) continue;
    final from = s.from.isAfter(session.from) ? s.from : session.from;
    final to = s.to.isBefore(session.to) ? s.to : session.to;
    if (!to.isAfter(from)) continue;
    (bySource[s.source] ??= []).add((stage: stage, from: from, to: to));
    if (stage != SleepStage.awake) {
      staged[s.source] =
          (staged[s.source] ?? Duration.zero) + to.difference(from);
    }
  }
  if (staged.isEmpty) return const [];
  final best = staged.entries.reduce((a, b) => b.value > a.value ? b : a).key;

  final segments = <SleepSegment>[];
  for (final s in bySource[best]!) {
    final after = segments.isEmpty ? s.from : segments.last.to;
    final from = s.from.isAfter(after) ? s.from : after;
    if (s.to.isAfter(from)) {
      segments.add((stage: s.stage, from: from, to: s.to));
    }
  }
  return segments;
}
