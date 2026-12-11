import 'dart:math' as math;

const int _minutesPerDay = 1440;

/// Minutes since local midnight, read off the wall clock.
int minuteOfDay(DateTime t) => t.hour * 60 + t.minute;

void _requireNotEmpty(List<int> m) {
  if (m.isEmpty) {
    throw ArgumentError.value(m, 'm', 'must not be empty');
  }
}

double _angle(int minutes) => 2 * math.pi * minutes / _minutesPerDay;

/// Mean clock time on a 1440-minute circle (atan2 of summed sines and
/// cosines), in [0, 1440). 23:50 and 00:10 average to midnight, not noon.
double circularMeanMinutes(List<int> m) {
  _requireNotEmpty(m);
  var s = 0.0;
  var c = 0.0;
  for (final x in m) {
    s += math.sin(_angle(x));
    c += math.cos(_angle(x));
  }
  final mean = math.atan2(s, c) * _minutesPerDay / (2 * math.pi);
  final wrapped = mean % _minutesPerDay;
  // `-0.0 % 1440` and tiny negatives can land on exactly 1440.
  return wrapped >= _minutesPerDay ? 0 : wrapped;
}

/// Spread of clock times: `sqrt(−2 ln R) · 1440 / 2π`, with R the length of
/// the mean vector (spec §4). Zero for one time or identical times.
double circularSdMinutes(List<int> m) {
  _requireNotEmpty(m);
  var s = 0.0;
  var c = 0.0;
  for (final x in m) {
    s += math.sin(_angle(x));
    c += math.cos(_angle(x));
  }
  final r = math.min(1.0, math.sqrt(s * s + c * c) / m.length);
  if (r <= 0) {
    // Times spread evenly round the clock: no meaningful mean.
    return _minutesPerDay / 2;
  }
  return math.sqrt(-2 * math.log(r)) * _minutesPerDay / (2 * math.pi);
}

/// `a − b` the short way round, in [−720, 720): 00:10 minus 23:50 is +20.
int circularDiffMinutes(int a, int b) {
  final d = (a - b) % _minutesPerDay;
  return d >= _minutesPerDay ~/ 2 ? d - _minutesPerDay : d;
}

/// The wall-clock minute halfway between [start] and [end], so a day sleep
/// from 08:00 to 15:00 sits at 11:30 and a night from 23:00 to 07:00 at
/// 03:00. An end that is not after the start gives the start (D14).
int midpointMinuteOfDay(DateTime start, DateTime end) {
  if (!end.isAfter(start)) return minuteOfDay(start);
  return minuteOfDay(start.add(end.difference(start) ~/ 2));
}
