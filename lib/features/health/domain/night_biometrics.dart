import 'dart:math' as math;

/// What a [BiometricSample] measures.
enum BiometricKind {
  heartRate,
  hrvSdnn,
  hrvRmssd,
  respiratoryRate,
  bloodOxygen,
  wristTemperature,
  skinTemperature,
}

/// One reading from the health store. [source] names the device or app that
/// wrote it.
typedef BiometricSample = ({
  DateTime from,
  DateTime to,
  BiometricKind kind,
  double value,
  String source,
});

/// Apple Health writes SDNN, Health Connect RMSSD: different quantities.
enum HrvMethod { sdnn, rmssd }

/// A skin temperature, or its change from the device's own baseline.
enum TempKind { absolute, delta }

/// Vitals can be stamped a little before or after the sleep they belong to
/// (heuristic).
const _vitalsMargin = Duration(minutes: 30);

/// Long enough to smooth one odd reading, short enough to find the low point of
/// the night (heuristic).
const _lowestHrWindow = Duration(minutes: 30);

/// A window with fewer readings than this says too little (heuristic).
const _lowestHrMinSamples = 3;

/// Skin in bed is never this cold and no change from baseline is this large
/// (heuristic).
const _absoluteTempFromC = 25.0;

/// Blood oxygen readings under this are counted (spec §2).
const _lowSpo2Pct = 90.0;

/// One night's vitals. A metric nobody measured is null with a count of zero.
class NightBiometrics {
  const NightBiometrics({
    required this.dateIso,
    this.source,
    this.hrvSource,
    this.respSource,
    this.spo2Source,
    this.tempSource,
    this.sleepingHrBpm,
    this.lowestHrBpm,
    this.hrSamples = 0,
    this.hrvMs,
    this.hrvMethod,
    this.hrvSamples = 0,
    this.respRateRpm,
    this.respSamples = 0,
    this.spo2Pct,
    this.spo2MinPct,
    this.spo2Low90Count = 0,
    this.spo2Samples = 0,
    this.tempC,
    this.tempKind,
    this.tempSamples = 0,
  });

  /// The day (`yyyy-MM-dd`, local) the night belongs to.
  final String dateIso;

  /// Where the heart rate came from. Every other signal names its own source,
  /// so nights are only ever compared device by device.
  final String? source;
  final String? hrvSource;
  final String? respSource;
  final String? spo2Source;
  final String? tempSource;

  /// Mean heart rate between bedtime and wake time.
  final double? sleepingHrBpm;

  /// Lowest mean over 30 minutes of the night.
  final double? lowestHrBpm;
  final int hrSamples;

  final double? hrvMs;
  final HrvMethod? hrvMethod;
  final int hrvSamples;

  final double? respRateRpm;
  final int respSamples;

  final double? spo2Pct;
  final double? spo2MinPct;
  final int spo2Low90Count;
  final int spo2Samples;

  /// A temperature or a change in it, as [tempKind] says.
  final double? tempC;
  final TempKind? tempKind;
  final int tempSamples;

  bool get isEmpty =>
      hrSamples == 0 &&
      hrvSamples == 0 &&
      respSamples == 0 &&
      spo2Samples == 0 &&
      tempSamples == 0;

  @override
  bool operator ==(Object other) =>
      other is NightBiometrics &&
      other.dateIso == dateIso &&
      other.source == source &&
      other.hrvSource == hrvSource &&
      other.respSource == respSource &&
      other.spo2Source == spo2Source &&
      other.tempSource == tempSource &&
      other.sleepingHrBpm == sleepingHrBpm &&
      other.lowestHrBpm == lowestHrBpm &&
      other.hrSamples == hrSamples &&
      other.hrvMs == hrvMs &&
      other.hrvMethod == hrvMethod &&
      other.hrvSamples == hrvSamples &&
      other.respRateRpm == respRateRpm &&
      other.respSamples == respSamples &&
      other.spo2Pct == spo2Pct &&
      other.spo2MinPct == spo2MinPct &&
      other.spo2Low90Count == spo2Low90Count &&
      other.spo2Samples == spo2Samples &&
      other.tempC == tempC &&
      other.tempKind == tempKind &&
      other.tempSamples == tempSamples;

  @override
  int get hashCode => Object.hashAll([
    dateIso,
    source,
    hrvSource,
    respSource,
    spo2Source,
    tempSource,
    sleepingHrBpm,
    lowestHrBpm,
    hrSamples,
    hrvMs,
    hrvMethod,
    hrvSamples,
    respRateRpm,
    respSamples,
    spo2Pct,
    spo2MinPct,
    spo2Low90Count,
    spo2Samples,
    tempC,
    tempKind,
    tempSamples,
  ]);
}

/// The vitals of the night slept from [bedtime] to [wakeTime].
///
/// Heart rate counts only while asleep; the other kinds also count within
/// [_vitalsMargin] either side. Each kind comes from the one source with the
/// most readings of it, and a tie goes to the source that sorts first as text,
/// so the order of [samples] never changes the result.
NightBiometrics nightBiometricsFrom({
  required String dateIso,
  required DateTime bedtime,
  required DateTime wakeTime,
  required Iterable<BiometricSample> samples,
}) {
  final from = bedtime.subtract(_vitalsMargin);
  final to = wakeTime.add(_vitalsMargin);
  bool inNight(BiometricSample s) => s.kind == BiometricKind.heartRate
      ? !s.from.isBefore(bedtime) && s.from.isBefore(wakeTime)
      : s.from.isBefore(to) && (s.to.isAfter(from) || !s.from.isBefore(from));

  final byKind = <BiometricKind, List<BiometricSample>>{};
  for (final s in samples) {
    if (_isPlausible(s) && inNight(s)) (byKind[s.kind] ??= []).add(s);
  }
  List<BiometricSample> of(BiometricKind kind) =>
      _mainSource(byKind[kind] ?? const []);

  final hr = of(BiometricKind.heartRate);
  final resp = of(BiometricKind.respiratoryRate);
  final oxygen = of(BiometricKind.bloodOxygen);
  final spo2 = [
    // Apple Health gives a fraction, Health Connect a percentage.
    for (final v in _values(oxygen)) v <= 1.0 ? v * 100 : v,
  ];

  // SDNN and RMSSD are not comparable: the one with more readings, else SDNN.
  final sdnn = of(BiometricKind.hrvSdnn);
  final rmssd = of(BiometricKind.hrvRmssd);
  final useRmssd = rmssd.length > sdnn.length;
  final hrv = useRmssd ? rmssd : sdnn;
  final hrvMethod = useRmssd ? HrvMethod.rmssd : HrvMethod.sdnn;

  // Nor are a temperature and a change in it: same rule, else absolute.
  final wrist = of(BiometricKind.wristTemperature);
  final skin = of(BiometricKind.skinTemperature);
  final thermal = skin.length > wrist.length ? skin : wrist;
  final temps = _values(thermal);
  final absolute = [
    for (final v in temps)
      if (v >= _absoluteTempFromC) v,
  ];
  final delta = [
    for (final v in temps)
      if (v < _absoluteTempFromC) v,
  ];
  final useDelta = delta.length > absolute.length;
  final temp = useDelta ? delta : absolute;
  final tempKind = useDelta ? TempKind.delta : TempKind.absolute;

  return NightBiometrics(
    dateIso: dateIso,
    source: hr.firstOrNull?.source,
    hrvSource: hrv.firstOrNull?.source,
    respSource: resp.firstOrNull?.source,
    spo2Source: oxygen.firstOrNull?.source,
    tempSource: thermal.firstOrNull?.source,
    sleepingHrBpm: _mean(_values(hr)),
    lowestHrBpm: _lowestWindowMean(hr),
    hrSamples: hr.length,
    hrvMs: _mean(_values(hrv)),
    hrvMethod: hrv.isEmpty ? null : hrvMethod,
    hrvSamples: hrv.length,
    respRateRpm: _mean(_values(resp)),
    respSamples: resp.length,
    spo2Pct: _mean(spo2),
    spo2MinPct: spo2.isEmpty ? null : spo2.reduce(math.min),
    spo2Low90Count: spo2.where((v) => v < _lowSpo2Pct).length,
    spo2Samples: spo2.length,
    tempC: _mean(temp),
    tempKind: temp.isEmpty ? null : tempKind,
    tempSamples: temp.length,
  );
}

/// The heart-rate readings between [from] and [to], from the one source with
/// the most of them, in time order: what [nightBiometricsFrom] counts for the
/// night, kept as a series instead of reduced to a mean.
List<BiometricSample> nightHeartRateReadings(
  Iterable<BiometricSample> samples, {
  required DateTime from,
  required DateTime to,
}) => _mainSource([
  for (final s in samples)
    if (s.kind == BiometricKind.heartRate &&
        _isPlausible(s) &&
        !s.from.isBefore(from) &&
        s.from.isBefore(to))
      s,
]);

/// False for a sensor fault: only a temperature change can be zero or below.
bool _isPlausible(BiometricSample s) =>
    s.value.isFinite &&
    (s.value > 0 ||
        s.kind == BiometricKind.wristTemperature ||
        s.kind == BiometricKind.skinTemperature);

/// The readings of the source that has the most, in time order.
List<BiometricSample> _mainSource(List<BiometricSample> samples) {
  if (samples.isEmpty) return const [];
  final counts = <String, int>{};
  for (final s in samples) {
    counts[s.source] = (counts[s.source] ?? 0) + 1;
  }
  final best = counts.keys.reduce((a, b) {
    final more = counts[b]!.compareTo(counts[a]!);
    return more > 0 || (more == 0 && b.compareTo(a) < 0) ? b : a;
  });
  return [
    for (final s in samples)
      if (s.source == best) s,
  ]..sort((a, b) {
    final byTime = a.from.compareTo(b.from);
    return byTime != 0 ? byTime : a.value.compareTo(b.value);
  });
}

List<double> _values(List<BiometricSample> samples) => [
  for (final s in samples) s.value,
];

double? _mean(List<double> values) =>
    values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;

/// The lowest mean of any [_lowestHrWindow] that starts at a reading and holds
/// [_lowestHrMinSamples] or more. [readings] are in time order.
double? _lowestWindowMean(List<BiometricSample> readings) {
  double? lowest;
  var end = 0;
  var sum = 0.0;
  for (var start = 0; start < readings.length; start++) {
    final t = readings[start].from;
    final close = t.add(_lowestHrWindow);
    while (end < readings.length && readings[end].from.isBefore(close)) {
      sum += readings[end].value;
      end++;
    }
    // Starting at the second reading of an instant would leave out the first.
    final opensWindow =
        start == 0 || !readings[start - 1].from.isAtSameMomentAs(t);
    if (opensWindow && end - start >= _lowestHrMinSamples) {
      final mean = sum / (end - start);
      if (lowest == null || mean < lowest) lowest = mean;
    }
    sum -= readings[start].value;
  }
  return lowest;
}
