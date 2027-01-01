import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/components/hx_why_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/night_scrub.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';

/// How long the ring takes to draw the night, and what follows it. All of it
/// fits in the 1.5 s the plan allows.
const sleepIntroDuration = Duration(milliseconds: 1300);

/// How long a tapped stage is brought forward on the ring.
const _pulseDuration = Duration(milliseconds: 700);

/// Last night at a glance: the ring, and one line on what happened.
///
/// On arrival or a night switch the ring draws, the score counts up and the
/// verdict fades in. With Reduce Motion on the card opens complete.
class SleepSummaryCard extends ConsumerStatefulWidget {
  const SleepSummaryCard({
    super.key,
    required this.record,
    required this.picture,
    required this.score,
    required this.usualScore,
    required this.goalHours,
    required this.headline,
    required this.use24h,
    this.onWhy,
    required this.takeIntro,
  });

  final SleepRecord record;
  final NightPicture picture;

  /// Null while the user's normal is being read.
  final SleepRecoveryScore? score;
  final int? usualScore;
  final double goalHours;

  /// The verdict's first line.
  final String headline;
  final bool use24h;

  /// Opens the reasons; only shown where no other card offers it.
  final VoidCallback? onWhy;

  /// Claims the animation for this selection when the card becomes visible.
  final bool Function() takeIntro;

  @override
  ConsumerState<SleepSummaryCard> createState() => _SleepSummaryCardState();
}

class _SleepSummaryCardState extends ConsumerState<SleepSummaryCard>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: sleepIntroDuration,
  );
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: _pulseDuration,
  );

  late final Animation<double> _draw = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.75, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _count = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.5, 0.95, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _verdict = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.7, 1, curve: Curves.easeOut),
  );

  /// Up to full and back down again.
  late final Animation<double> _pulse = _pulseController.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0,
          end: 1,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1,
          end: 0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 1,
      ),
    ]),
  );
  SleepStage? _pulseStage;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.takeIntro() && !HxMotion.isReduced(context)) {
      _intro.forward();
    } else {
      _intro.value = 1;
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _onFocus(NightFocus? focus) {
    if (focus is! StageFocus || HxMotion.isReduced(context)) return;
    setState(() => _pulseStage = focus.stage);
    _pulseController.forward(from: 0);
  }

  /// The score pill, with the score [shown] so far.
  String? _pillText(int shown) {
    final s = widget.score?.score;
    if (s == null) return null;
    final usual = widget.usualScore;
    if (usual == null) return 'Score $shown';
    final diff = s - usual;
    return diff == 0
        ? 'Score $shown · your usual'
        : 'Score $shown · ${diff > 0 ? '+' : ''}$diff vs usual';
  }

  /// Said when the ring cannot show the night in full.
  String? get _missing => switch (widget.picture) {
    StagedNight() => null,
    TimedNight() => 'No sleep stages were recorded for this night.',
    UntimedNight() =>
      widget.record.isManual
          ? 'Logged by hand, so there are no times to draw.'
          : 'No bedtime or wake time was recorded for this night.',
  };

  @override
  Widget build(BuildContext context) {
    ref.listen<NightFocus?>(
      sleepNightFocusProvider,
      (_, next) => _onFocus(next),
    );
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
    );
    final picture = widget.picture;
    final record = widget.record;
    final times = switch (picture) {
      StagedNight(:final from, :final to) => (from, to),
      TimedNight(:final from, :final to) => (from, to),
      UntimedNight() => null,
    };
    final missing = _missing;
    final score = widget.score;

    // The sleeping figure, smaller once large text needs the room.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final drawn = context.hxLook.showsDoodles;
    final middle = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (drawn)
          HxDoodle(HxDoodleId.sleep, size: large ? 40 : 72)
        else
          Icon(Icons.bedtime_rounded, color: hx.domainRecovery, size: 22),
        if (score != null)
          FittedBox(
            child: Text(
              score.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                // Tighter under the figure, so the pill stays off the ring.
                height: drawn ? 1.1 : null,
              ),
            ),
          ),
        Text(
          '${formatSleepDuration(record.totalHours)} asleep',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (_pillText(0) != null) ...[
          SizedBox(height: drawn ? 3 : 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color:
                  context.hxTrack ?? hx.domainRecovery.withValues(alpha: 0.15),
              borderRadius: HxRadius.pillAll,
            ),
            child: AnimatedBuilder(
              animation: _count,
              builder: (context, _) => FittedBox(
                child: Text(
                  _pillText((score!.score * _count.value).round())!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    // Sage's track is dark enough to wash out the softer ink.
                    color: context.hxTrack == null ? null : hx.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );

    final card = Column(
      children: [
        Consumer(
          builder: (context, ref, _) => SleepRing(
            picture: picture,
            goalFraction: widget.goalHours <= 0
                ? 0
                : record.totalHours / widget.goalHours,
            reveal: _draw,
            pulse: _pulse,
            pulseStage: _pulseStage,
            scrubAt: ref.watch(
              sleepNightFocusProvider.select(
                (f) => f is ScrubFocus ? f.at : null,
              ),
            ),
            plate: context.hxPlate,
            // With the figure on top, the column sits a little high so the
            // pill clears the ring.
            child: context.hxLook.showsDoodles
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: middle,
                  )
                : middle,
          ),
        ),
        if (times case (final from, final to))
          SizedBox(
            width: 260,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _Time(label: 'bedtime', time: from, use24h: widget.use24h),
                _Time(label: 'wake', time: to, use24h: widget.use24h),
              ],
            ),
          ),
        if (picture is StagedNight) ...[
          const SizedBox(height: 10),
          const _Legend(),
        ],
        if (missing != null) ...[
          const SizedBox(height: 8),
          Text(missing, style: muted, textAlign: TextAlign.center),
        ],
        const SizedBox(height: 14),
        FadeTransition(
          opacity: _verdict,
          child: Text(
            widget.headline,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ),
        if (widget.onWhy != null) HxWhyButton(onPressed: widget.onWhy),
      ],
    );
    // Glass pages leave the ring on the background; a tile holds it.
    return HxTint.fillOf(context) == null
        ? card
        : GlassContainer(padding: const EdgeInsets.all(18), child: card);
  }
}

class _Time extends StatelessWidget {
  const _Time({required this.label, required this.time, required this.use24h});

  final String label;
  final DateTime time;
  final bool use24h;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          clockText(time, use24h: use24h),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.hx.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: context.hx.onSurfaceVariant,
      fontSize: 11,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      children: [
        for (final stage in const [
          SleepStage.deep,
          SleepStage.light,
          SleepStage.rem,
          SleepStage.awake,
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: sleepStageColor(stage, HxSleepStages.of(context)),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(sleepStageName(stage), style: style),
            ],
          ),
      ],
    );
  }
}
