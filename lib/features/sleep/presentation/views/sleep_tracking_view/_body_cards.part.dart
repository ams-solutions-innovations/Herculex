part of '../sleep_tracking_view.dart';

/// The overnight signals that are not HRV or heart rate, which have their own
/// cards.
const _otherVitals = [
  SleepMetric.respRate,
  SleepMetric.spo2,
  SleepMetric.temperature,
];

extension on _SleepTrackingViewState {
  Widget? _bodyCard(SleepCard card, _Night night) {
    final report = night.report;
    switch (card) {
      case SleepCard.hrv:
        return _hrvCard(night);
      case SleepCard.heartRate:
        return _heartRateCard(night);
      case SleepCard.vitals:
        if (report == null) return null;
        return SleepVitalsSection(
          deviations: report.deviations,
          isLastNight: night.isToday,
          metrics: _otherVitals,
          title: 'BREATHING AND BLOOD OXYGEN',
        );
      case SleepCard.hrvTrend:
        return report == null ? null : SleepHrvTrendCard(trend: report.hrv);
      case SleepCard.training:
        final impact = night.impact;
        if (!night.isToday || impact == null) return null;
        return SleepTrainingMeterCard(
          impact: impact,
          onDetails: () => SleepTrainingSheet.show(context, impact),
          action: SleepApplyToWorkout(impact: impact),
        );
      case SleepCard.tonight:
        final outlook = report?.outlook;
        if (!night.isToday || outlook == null) return null;
        final outlookCard = SleepTonightOutlookCard.hasContent(outlook)
            ? SleepTonightOutlookCard(
                outlook: outlook,
                use24h: night.use24h,
                onTry: night.canTry ? _tryPattern : null,
                onWindDown: () => context.push(AppRoutes.sleepWindDown),
              )
            : null;
        // The alarm sits under Tonight, in the same slot, so the card layout
        // the person chose is untouched. It is left out on a build that
        // cannot set one.
        final kind = ref.watch(alarmKindProvider).valueOrNull;
        final alarmCard = kind == null || kind == AlarmKind.none
            ? null
            : SleepWakeAlarmCard(kind: kind);
        if (outlookCard == null || alarmCard == null) {
          return outlookCard ?? alarmCard;
        }
        return Column(
          children: [
            outlookCard,
            const SizedBox(height: HxSpace.x4),
            alarmCard,
          ],
        );
      default:
        return null;
    }
  }

  /// The vitals of the seven nights ending on the night shown.
  List<SleepMetricNight> _sevenNights(
    _Night night,
    double? shown,
    double? Function(NightFeatures features) of,
  ) {
    final features = {
      for (final n in ref.watch(nightFeaturesProvider).valueOrNull ?? const [])
        n.dateIso: n,
    };
    return [
      for (final day in _weekEnding(night.date))
        (
          day: day,
          value: _sameDay(day, night.date)
              ? shown
              : switch (features[dateIso(day)]) {
                  final f? => of(f),
                  null => null,
                },
        ),
    ];
  }

  Widget? _hrvCard(_Night night) {
    final vitals = ref.watch(selectedNightBiometricsProvider).valueOrNull;
    final nights = _sevenNights(night, vitals?.hrvMs, (f) => f.vitals?.hrvMs);
    if (nights.every((n) => n.value == null)) return null;
    return SleepMetricBarsCard(
      title: 'HRV',
      unit: 'ms',
      nights: nights,
      usual: night.usualOf(SleepMetric.hrv),
      isLastNight: night.isToday,
    );
  }

  /// The best heart rate figure the night has, against the nights that were
  /// measured the same way.
  Widget? _heartRateCard(_Night night) {
    final vitals = ref.watch(selectedNightBiometricsProvider).valueOrNull;
    final rate = NightHeartRate.of(
      lowest: vitals?.lowestHrBpm,
      sleeping: vitals?.sleepingHrBpm,
      dailyResting: night.record?.restingHr,
    );
    if (rate == null) return null;
    final records = night.recordsByDay;
    final (title, metric) = switch (rate.source) {
      NightHeartRateSource.lowest => (
        'LOWEST HEART RATE',
        SleepMetric.lowestHr,
      ),
      NightHeartRateSource.sleeping => (
        'HEART RATE ASLEEP',
        SleepMetric.sleepingHr,
      ),
      NightHeartRateSource.dailyResting => ('RESTING HEART RATE (DAY)', null),
    };
    return SleepMetricBarsCard(
      title: title,
      unit: 'bpm',
      nights: _sevenNights(
        night,
        rate.bpm,
        (f) => switch (rate.source) {
          NightHeartRateSource.lowest => f.vitals?.lowestHrBpm,
          NightHeartRateSource.sleeping => f.vitals?.sleepingHrBpm,
          NightHeartRateSource.dailyResting => records[f.dateIso]?.restingHr,
        },
      ),
      usual: metric == null ? null : night.usualOf(metric),
      higherIsBetter: false,
      isLastNight: night.isToday,
      footer: metric == null
          ? const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('A daily reading, not measured overnight.'),
            )
          : null,
    );
  }
}
