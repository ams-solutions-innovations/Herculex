// Which heart rate stands for a night. Pure Dart.

/// Where a [NightHeartRate] came from, best first.
enum NightHeartRateSource {
  /// The lowest half hour of the night.
  lowest,

  /// The average between bedtime and wake time.
  sleeping,

  /// The health app's one resting figure for the whole day.
  dailyResting,
}

class NightHeartRate {
  const NightHeartRate(this.bpm, this.source);

  final double bpm;
  final NightHeartRateSource source;

  /// The best figure there is, or null when nothing measured one.
  static NightHeartRate? of({
    double? lowest,
    double? sleeping,
    double? dailyResting,
  }) {
    if (lowest != null) {
      return NightHeartRate(lowest, NightHeartRateSource.lowest);
    }
    if (sleeping != null) {
      return NightHeartRate(sleeping, NightHeartRateSource.sleeping);
    }
    if (dailyResting != null) {
      return NightHeartRate(dailyResting, NightHeartRateSource.dailyResting);
    }
    return null;
  }
}
