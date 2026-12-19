part of '../sleep_tracking_view.dart';

extension on _SleepTrackingViewState {
  Widget? _lastNightCard(SleepCard card, _Night night, SleepCardLayout layout) {
    final record = night.record;
    final verdict = night.verdict;
    switch (card) {
      case SleepCard.summary:
        if (record == null) {
          return _NoNight(
            onLog: () => ManualSleepEntrySheet.show(
              context,
              initialRecord: null,
              dateIso: night.iso,
            ),
          );
        }
        if (verdict == null) return null;
        // "Why?" sits on the card below, when there is one to sit on.
        final todayShown =
            night.isToday &&
            layout
                .visibleIn(SleepCardGroup.lastNight)
                .contains(SleepCard.today);
        // The ring draws the night on the first open of each day only.
        final intro = ref.read(sleepIntroStoreProvider);
        final today = dateIso(night.now);
        return SleepSummaryCard(
          playIntro: intro.shouldPlayOn(today),
          onIntroStarted: () => unawaited(intro.markPlayed(today)),
          record: record,
          picture: night.picture!,
          score: night.score,
          usualScore: ref.watch(usualSleepScoreProvider(night.iso)),
          goalHours: night.goalHours,
          headline: verdict.headline,
          use24h: night.use24h,
          onWhy: todayShown ? null : () => _openWhy(night),
        );
      case SleepCard.today:
        if (!night.isToday || verdict == null) return null;
        return SleepTodayCard(
          verdict: verdict,
          onWhy: () => _openWhy(night),
          onTraining: verdict.action == null
              ? null
              : () => SleepTrainingSheet.show(context, night.impact!),
        );
      case SleepCard.timeline:
        return switch (night.picture) {
          final StagedNight staged => SleepTimelineCard(
            night: staged,
            use24h: night.use24h,
            asleepPercent: (record!.sleepEfficiency * 100).round(),
            onFocus: (at) => ref.read(sleepNightFocusProvider.notifier).state =
                at == null ? null : ScrubFocus(at),
          ),
          _ => null,
        };
      case SleepCard.stages:
        final stages = night.stages;
        if (stages == null) return null;
        final picture = night.picture;
        return SleepStageTiles(
          onStageTap: _pointAtStage,
          stages: stages,
          usuals: night.usuals,
          wakeUps: picture is StagedNight
              ? awakenings(picture.segments).length
              : null,
        );
      default:
        return null;
    }
  }

  /// Brings the stage's stretches forward on the ring.
  void _pointAtStage(SleepStage stage) {
    final focus = ref.read(sleepNightFocusProvider.notifier);
    focus.state = StageFocus(stage, switch (focus.state) {
      StageFocus(:final nonce) => nonce + 1,
      _ => 1,
    });
  }

  void _openWhy(_Night night) => SleepWhySheet.show(
    context,
    SleepWhySheet.night(
      impact: night.impact!,
      report: night.report,
      score: night.score,
      deepMinutes: night.stages?.deepMinutes,
      usualDeep: night.usuals?.deep,
    ),
  );
}

/// Said in the ring's place for a night with nothing recorded.
class _NoNight extends StatelessWidget {
  const _NoNight({required this.onLog});

  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) => GlassContainer(
    padding: const EdgeInsets.all(20),
    child: Column(
      children: [
        Icon(Icons.bedtime_rounded, color: context.hx.domainRecovery, size: 28),
        const SizedBox(height: 8),
        Text(
          'No sleep recorded for this night.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        TextButton(onPressed: onLog, child: const Text('Log it by hand')),
      ],
    ),
  );
}
