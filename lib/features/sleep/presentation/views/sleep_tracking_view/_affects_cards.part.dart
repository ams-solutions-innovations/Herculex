part of '../sleep_tracking_view.dart';

extension on _SleepTrackingViewState {
  Widget? _affectsCard(SleepCard card, _Night night, SleepCardLayout layout) {
    final report = night.report;
    switch (card) {
      case SleepCard.patterns:
        return report == null
            ? null
            : SleepPatternsCard(
                patterns: report.patterns,
                onTry: night.canTry ? _tryPattern : null,
              );
      case SleepCard.standout:
        if (report == null) return null;
        final insights = _standout(report.insights, layout);
        return insights.isEmpty
            ? null
            : SleepInsightsSection(insights: insights);
      case SleepCard.lifting:
        final correlation = ref
            .watch(sleepLiftingCorrelationProvider)
            .valueOrNull;
        return correlation == null
            ? null
            : SleepLiftingCorrelationChart(correlation: correlation);
      case SleepCard.tags:
        return report == null
            ? null
            : SleepEveningTagsRow(
                nightIso: night.iso,
                dayBefore: report.dayBefore,
                use24h: night.use24h,
              );
      case SleepCard.coach:
        if (report == null || !SleepCoachCard.shouldShow(report)) return null;
        return SleepCoachCard(
          report: report,
          nightIso: night.iso,
          needHours: night.goalHours,
        );
      default:
        return null;
    }
  }

  /// The findings no other card on the page already says: sleep debt has its
  /// own card in Week and patterns have theirs above. A card the user has
  /// switched off gives its finding back.
  List<SleepInsight> _standout(List<SleepInsight> all, SleepCardLayout layout) {
    final said = {
      if (layout.visibleIn(SleepCardGroup.week).contains(SleepCard.debt))
        InsightKind.debt,
      if (layout.visibleIn(SleepCardGroup.affects).contains(SleepCard.patterns))
        InsightKind.pattern,
    };
    return [
      for (final insight in all)
        if (!said.contains(insight.kind)) insight,
    ];
  }
}
