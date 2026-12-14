import 'package:herculex/features/sleep/domain/intelligence/circular_time.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';

const int _minutesPerDay = 1440;

/// How regular the user's sleep timing is.
class SleepRhythm {
  const SleepRhythm({
    this.sri,
    this.sriPairs = 0,
    this.bedtimeSdMin,
    this.wakeSdMin,
    this.usualBedtimeMinute,
    this.usualMidpointMinute,
    this.weekendShiftMin,
    this.weekendLaterMin,
    this.weekdayBedtimeMinute,
    this.weekendBedtimeMinute,
    this.freeNights = 0,
    this.workNights = 0,
  });

  /// Sleep Regularity Index, 0–100 (Phillips 2017), or null before
  /// [SleepIntelligenceParams.sriMinPairs] observed day pairs.
  final double? sri;
  final int sriPairs;

  /// Circular spread of bedtime and wake time over the last two weeks.
  final double? bedtimeSdMin;
  final double? wakeSdMin;

  /// Circular means over the same nights, as minutes since midnight.
  final int? usualBedtimeMinute;
  final int? usualMidpointMinute;

  /// How far weekend sleep sits from weekday sleep, in minutes, either way.
  final double? weekendShiftMin;

  /// The same distance with its direction: positive when weekend sleep comes
  /// later, negative when it comes earlier.
  final double? weekendLaterMin;

  /// Usual bedtime before work days and before free days, over the same nights
  /// as the weekend shift and only when it has enough of both.
  final int? weekdayBedtimeMinute;
  final int? weekendBedtimeMinute;
  final int freeNights;
  final int workNights;
}

/// A night whose main sleep we know the hours of. Hand-entered nights and
/// nights without times are skipped: they say nothing about timing.
bool _isTimed(NightFeatures n) =>
    !n.isManual &&
    n.bedtime != null &&
    n.wakeTime != null &&
    n.wakeTime!.isAfter(n.bedtime!);

SleepRhythm computeRhythm(
  List<NightFeatures> nights, {
  required String asOfIso,
}) {
  final timed = [
    for (final n in nights)
      if (_isTimed(n) && n.dateIso.compareTo(asOfIso) <= 0) n,
  ];

  final sri = _regularity(timed, asOfIso);

  final recent = _within(timed, asOfIso, SleepIntelligenceParams.sriWindowDays);
  final enough = recent.length >= SleepIntelligenceParams.rhythmMinNights;
  final bedtimes = [for (final n in recent) minuteOfDay(n.bedtime!)];
  final wakes = [for (final n in recent) minuteOfDay(n.wakeTime!)];
  final midpoints = [for (final n in recent) n.midpointMinute!];

  final shift = _weekendShift(timed, asOfIso);
  int? bedtimeOf({required bool free}) => shift.minutes == null
      ? null
      : circularMeanMinutes([
              for (final n in _within(
                timed,
                asOfIso,
                SleepIntelligenceParams.jetlagWindowNights,
              ))
                if (isFreeNight(n.dateIso) == free) minuteOfDay(n.bedtime!),
            ]).round() %
            _minutesPerDay;

  return SleepRhythm(
    sri: sri.sri,
    sriPairs: sri.pairs,
    bedtimeSdMin: enough ? circularSdMinutes(bedtimes) : null,
    wakeSdMin: enough ? circularSdMinutes(wakes) : null,
    usualBedtimeMinute: enough
        ? circularMeanMinutes(bedtimes).round() % _minutesPerDay
        : null,
    usualMidpointMinute: enough
        ? circularMeanMinutes(midpoints).round() % _minutesPerDay
        : null,
    weekendShiftMin: shift.minutes?.abs(),
    weekendLaterMin: shift.minutes,
    weekdayBedtimeMinute: bedtimeOf(free: false),
    weekendBedtimeMinute: bedtimeOf(free: true),
    freeNights: shift.free,
    workNights: shift.work,
  );
}

/// The nights dated in the [days] calendar days ending [asOfIso].
List<NightFeatures> _within(
  List<NightFeatures> nights,
  String asOfIso,
  int days,
) {
  final from = addIsoDays(asOfIso, -(days - 1));
  return [
    for (final n in nights)
      if (n.dateIso.compareTo(from) >= 0 && n.dateIso.compareTo(asOfIso) <= 0)
        n,
  ];
}

({double? sri, int pairs}) _regularity(
  List<NightFeatures> timed,
  String asOfIso,
) {
  final window = _within(timed, asOfIso, SleepIntelligenceParams.sriWindowDays);
  final dates = {for (final n in window) n.dateIso};

  // Night D+1 covers the evening of day D and night D its morning, so day D
  // is observed only when both exist.
  final observed = [
    for (var i = SleepIntelligenceParams.sriWindowDays - 1; i >= 1; i--)
      if (dates.contains(addIsoDays(asOfIso, -i)) &&
          dates.contains(addIsoDays(asOfIso, -i + 1)))
        addIsoDays(asOfIso, -i),
  ];
  final observedSet = observed.toSet();

  final cache = <String, List<bool>>{};
  List<bool> asleepOn(String iso) => cache[iso] ??= _asleepMinutes(window, iso);

  var agree = 0;
  var compared = 0;
  var pairs = 0;
  for (final d in observed) {
    final next = addIsoDays(d, 1);
    if (!observedSet.contains(next)) continue;
    final a = asleepOn(d);
    final b = asleepOn(next);
    for (var m = 0; m < _minutesPerDay; m++) {
      if (a[m] == b[m]) agree++;
    }
    compared += _minutesPerDay;
    pairs++;
  }

  if (pairs < SleepIntelligenceParams.sriMinPairs) {
    return (sri: null, pairs: pairs);
  }
  return (sri: 100 * (2 * agree / compared - 1), pairs: pairs);
}

/// Asleep or not for each wall-clock minute of [dayIso], from the main-sleep
/// intervals. Read off the wall clock, so a daylight-saving change moves
/// nothing.
List<bool> _asleepMinutes(List<NightFeatures> nights, String dayIso) {
  final day = parseIsoDay(dayIso);
  final start = DateTime(day.year, day.month, day.day);
  final end = DateTime(day.year, day.month, day.day + 1);
  final overlapping = [
    for (final n in nights)
      if (n.bedtime!.isBefore(end) && n.wakeTime!.isAfter(start)) n,
  ];
  return [
    for (var m = 0; m < _minutesPerDay; m++)
      () {
        final t = DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
        return overlapping.any(
          (n) => !t.isBefore(n.bedtime!) && t.isBefore(n.wakeTime!),
        );
      }(),
  ];
}

({double? minutes, int free, int work}) _weekendShift(
  List<NightFeatures> timed,
  String asOfIso,
) {
  final window = _within(
    timed,
    asOfIso,
    SleepIntelligenceParams.jetlagWindowNights,
  );
  final free = [
    for (final n in window)
      if (isFreeNight(n.dateIso)) n.midpointMinute!,
  ];
  final work = [
    for (final n in window)
      if (!isFreeNight(n.dateIso)) n.midpointMinute!,
  ];
  if (free.length < SleepIntelligenceParams.jetlagMinFree ||
      work.length < SleepIntelligenceParams.jetlagMinWork) {
    return (minutes: null, free: free.length, work: work.length);
  }
  final diff = circularDiffMinutes(
    circularMeanMinutes(free).round(),
    circularMeanMinutes(work).round(),
  );
  return (minutes: diff.toDouble(), free: free.length, work: work.length);
}
