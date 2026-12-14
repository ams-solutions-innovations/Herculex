/// "7h 15m", or "8h" on the hour. Rounds to whole minutes first, so a value
/// just under the hour never reads "7h 60m".
String formatSleepDuration(double hours) {
  final minutes = (hours * 60).round();
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

/// "45 min" under an hour, "1h 30m" from there.
String formatSleepMinutes(int minutes) =>
    minutes < 60 ? '$minutes min' : formatSleepDuration(minutes / 60);
