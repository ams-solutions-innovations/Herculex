part of '../sleep_tracking_view.dart';

extension on _SleepTrackingViewState {
  Widget? _weekCard(SleepCard card, _Night night) {
    final report = night.report;
    final records = night.recordsByDay;
    final week = _weekEnding(night.date);
    List<double> hoursOf(List<DateTime> days) => [
      for (final d in days)
        if (records[dateIso(d)] case final r?) r.totalHours,
    ];

    switch (card) {
      case SleepCard.average:
        final thisWeek = hoursOf(week);
        final lastWeek = hoursOf(_weekEnding(night.date.addDays(-7)));
        if (thisWeek.isEmpty && lastWeek.isEmpty) return null;
        return SleepWeekAverageCard(
          end: night.date,
          thisWeek: thisWeek,
          lastWeek: lastWeek,
        );
      case SleepCard.bedtimes:
        if (!week.any((d) => records[dateIso(d)]?.bedtime != null)) return null;
        return SleepBedtimeChart(
          nights: [
            for (final day in week)
              (
                day: day,
                bedtime: records[dateIso(day)]?.bedtime,
                wake: records[dateIso(day)]?.wakeTime,
                segments:
                    ref
                        .watch(sleepSegmentsForNightProvider(dateIso(day)))
                        .valueOrNull ??
                    const [],
              ),
          ],
          use24h: night.use24h,
          usualBedtimeMinute: report?.rhythm.usualBedtimeMinute,
        );
      case SleepCard.regularity:
        return report == null
            ? null
            : SleepRhythmCard(rhythm: report.rhythm, use24h: night.use24h);
      case SleepCard.debt:
        if (report == null) return null;
        return SleepDebtCard(
          debt: report.debt,
          week: [
            for (final day in week)
              (day: day, hours: records[dateIso(day)]?.totalHours),
          ],
          goalHours: night.goalHours,
          onEditGoal: () => SleepGoalSheet.show(
            context,
            freeDayAverageHours: report.debt.freeDayAverageHours,
          ),
          onWhy: () => SleepWhySheet.show(
            context,
            SleepWhySheet.research(
              subtitle: "Sleep you're missing",
              note: researchNoteById('debt'),
            ),
          ),
        );
      case SleepCard.nights:
        if (!week.any((d) => records[dateIso(d)] != null)) return null;
        return SleepNightBarsCard(
          nights: [
            for (final day in week)
              (
                day: day,
                score: switch (records[dateIso(day)]) {
                  final r? => ref.watch(sleepScoreProvider(r))?.score,
                  null => null,
                },
                // Today's night may simply not have arrived yet; why an
                // older one is missing is not known.
                why: records[dateIso(day)] != null
                    ? null
                    : night.isDay(day)
                    ? 'Not synced yet'
                    : 'No data',
              ),
          ],
          onOpen: _showDate,
        );
      case SleepCard.trend:
        return night.history.when(
          data: (history) => SleepGradientTrendChart(
            history: history,
            targetHours: night.goalHours,
            todayIso: night.todayIso,
          ),
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (e, _) => Center(child: Text('Error loading trend: $e')),
        );
      case SleepCard.wakeTimes:
        final pattern = ref.watch(wakePatternProvider).valueOrNull;
        return pattern == null
            ? null
            : SleepWakePatternCard(
                pattern: pattern,
                today: night.sleepDay.date,
              );
      default:
        return null;
    }
  }
}
