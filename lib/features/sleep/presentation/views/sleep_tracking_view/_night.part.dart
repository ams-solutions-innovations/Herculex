part of '../sleep_tracking_view.dart';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The seven days ending [end], oldest first.
List<DateTime> _weekEnding(DateTime end) => [
  for (var i = 6; i >= 0; i--) end.addDays(-i),
];

/// What the cards of one build are drawn from: the night on screen.
class _Night {
  const _Night({
    required this.date,
    required this.now,
    required this.record,
    required this.picture,
    required this.report,
    required this.score,
    required this.impact,
    required this.verdict,
    required this.usuals,
    required this.history,
    required this.goalHours,
    required this.use24h,
    required this.canTry,
  });

  final DateTime date;
  final DateTime now;
  final SleepRecord? record;

  /// Null without a record.
  final NightPicture? picture;
  final SleepIntelligenceReport? report;
  final SleepRecoveryScore? score;
  final SleepWeightliftingImpact? impact;
  final SleepVerdict? verdict;
  final StageUsuals? usuals;

  /// Every recorded night, newest first.
  final AsyncValue<List<SleepRecord>> history;
  final double goalHours;
  final bool use24h;

  /// One trial at a time: nothing new is offered while one is running.
  final bool canTry;

  _Night withVerdict(SleepVerdict verdict) => _Night(
    date: date,
    now: now,
    record: record,
    picture: picture,
    report: report,
    score: score,
    impact: impact,
    verdict: verdict,
    usuals: usuals,
    history: history,
    goalHours: goalHours,
    use24h: use24h,
    canTry: canTry,
  );

  String get iso => dateIso(date);
  bool get isToday => _sameDay(date, now);

  Map<String, SleepRecord> get recordsByDay => {
    for (final r in history.valueOrNull ?? const <SleepRecord>[]) r.dateIso: r,
  };

  /// The night's stage minutes, only when the source recorded stages.
  SleepStageBreakdown? get stages {
    final s = record?.stages;
    return s != null && s.totalSleepMinutes > 0 ? s : null;
  }

  MetricDeviation? deviationOf(SleepMetric metric) {
    for (final d in report?.deviations ?? const <MetricDeviation>[]) {
      if (d.metric == metric) return d;
    }
    return null;
  }

  /// The usual range of [metric] in the unit the page shows.
  ({double low, double high})? usualOf(SleepMetric metric) {
    final range = deviationOf(metric)?.usualRange;
    return range == null
        ? null
        : (
            low: metricShownValue(metric, range.low),
            high: metricShownValue(metric, range.high),
          );
  }
}

extension on _SleepTrackingViewState {
  _Night _readNight(WidgetRef ref) {
    final now = ref.watch(clockProvider).now();
    final date = ref.watch(selectedSleepDateProvider);
    final iso = dateIso(date);
    final isToday = _sameDay(date, now);
    final goalHours = ref.watch(sleepTargetHoursProvider);
    final use24h = ref.watch(use24HourClockProvider);
    final record = ref.watch(selectedSleepRecordProvider).valueOrNull;
    final report = ref.watch(sleepIntelligenceProvider(iso)).valueOrNull;
    final history = ref.watch(sleepHistoryProvider(sleepTrendHistoryDays));
    // The score and the lifting suggestion both need a recorded night.
    final score = record == null ? null : ref.watch(sleepScoreProvider(record));
    final impact = record == null
        ? null
        : liftingImpactFor(
            record,
            goalHours: goalHours,
            sleepScore: score?.score,
          );
    final picture = record == null
        ? null
        : nightPictureFor(
            record,
            ref.watch(sleepSegmentsForNightProvider(iso)).valueOrNull ??
                const [],
          );
    final usuals = record?.stages == null
        ? null
        : ref.watch(sleepStageUsualsProvider(iso)).valueOrNull;
    final canTry =
        ref.watch(sleepTrialProgressProvider).valueOrNull?.result.status !=
        TrialStatus.running;

    final night = _Night(
      date: date,
      now: now,
      record: record,
      picture: picture,
      report: report,
      score: score,
      impact: impact,
      verdict: null,
      usuals: usuals,
      history: history,
      goalHours: goalHours,
      use24h: use24h,
      canTry: canTry,
    );
    if (record == null || impact == null) return night;

    final workout = isToday
        ? ref.watch(todaysScheduledWorkoutProvider).valueOrNull
        : null;
    final usualSleep = night.deviationOf(SleepMetric.totalSleep)?.baseline;
    final deep = night.stages?.deepMinutes;
    final usualDeep = usuals?.deep;
    final bedtime = isToday ? report?.outlook?.suggestedBedtime : null;
    final verdict = composeSleepVerdict(
      SleepVerdictInput(
        score: score?.score,
        sleptHours: record.totalHours,
        needHours: goalHours,
        usualHours: usualSleep == null ? null : usualSleep.median / 60,
        debtHours: report?.debt.debtHours ?? 0,
        readiness: impact.readinessLevel,
        deepAboveUsual:
            deep != null &&
            usualDeep != null &&
            deep >
                usualDeep
                    .usualRange(
                      madFloor: SleepIntelligenceParams.stageMadFloorMin,
                    )
                    .high,
        trainingTitle: workout == null || workout.isDone ? null : workout.title,
        bedtimeText: bedtime == null
            ? null
            : clockText(bedtime, use24h: use24h),
      ),
    );
    return night.withVerdict(verdict);
  }
}
