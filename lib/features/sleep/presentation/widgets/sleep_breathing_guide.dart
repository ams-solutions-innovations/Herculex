import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/breathing_cycle.dart';

/// The guided 4-7-8 breath: a ring that fills and empties, the words for each
/// part, its count, and a light buzz at every change. It waits for Start, runs
/// four rounds and stops by itself. It also stops counting while the app is in
/// the background.
///
/// With motion reduced the ring stands still; the words, the count and the
/// buzzes go on, because they are the guide. Only a transform and an opacity
/// move, so nothing is laid out again.
class SleepBreathingGuide extends StatefulWidget {
  const SleepBreathingGuide({super.key});

  /// The smallest the circle gets, as a share of its full size.
  static const smallestScale = 0.62;

  /// The size the circle sits at while it runs without moving.
  static const stillFullness = 0.5;

  @override
  State<SleepBreathingGuide> createState() => _SleepBreathingGuideState();
}

enum _Stage { before, running, done }

class _SleepBreathingGuideState extends State<SleepBreathingGuide>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _size = 200.0;

  late final AnimationController _controller;
  _Stage _stage = _Stage.before;

  /// The part last buzzed for, so each change buzzes once.
  int _part = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller =
        AnimationController(
            vsync: this,
            duration: BreathingCycle.total,
            // The count is a clock: "remove animations" must not rush it.
            animationBehavior: AnimationBehavior.preserve,
          )
          ..addListener(_follow)
          ..addStatusListener(_finish);
  }

  Duration get _elapsed => BreathingCycle.total * _controller.value;

  /// Buzzes and rebuilds the words when a new part or second begins.
  void _follow() {
    if (_stage != _Stage.running || _controller.value >= 1) return;
    final elapsed = _elapsed;
    final part =
        (BreathingCycle.roundAt(elapsed) - 1) * BreathPhase.values.length +
        BreathingCycle.phaseAt(elapsed).index;
    if (part == _part) return;
    _part = part;
    Haptics.light();
  }

  void _finish(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    Haptics.light();
    setState(() => _stage = _Stage.done);
  }

  void _start() {
    _part = -1;
    setState(() => _stage = _Stage.running);
    _controller.forward(from: 0);
    _follow();
  }

  void _stop() {
    _controller.stop();
    setState(() => _stage = _Stage.before);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_stage != _Stage.running) return;
    if (state == AppLifecycleState.resumed) {
      if (!_controller.isAnimating) _controller.forward();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  (String, String) get _words => switch (_stage) {
    _Stage.before => (
      'Ready when you are',
      'Sit or lie down. Rest your tongue behind your top teeth.',
    ),
    _Stage.done => ('Done', 'Breathe normally. Ready for bed.'),
    _Stage.running => switch (BreathingCycle.phaseAt(_elapsed)) {
      BreathPhase.inhale => ('Breathe in', 'Quietly, through your nose.'),
      BreathPhase.hold => ('Hold', 'Keep still. Let your shoulders drop.'),
      BreathPhase.exhale => (
        'Breathe out',
        'Slowly, through your mouth, with a soft whoosh.',
      ),
    },
  };

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final still = HxMotion.isReduced(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
    );

    // Built once: the breath moves these, it never rebuilds them.
    final halo = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hx.domainRecovery.withValues(alpha: 0.18),
      ),
    );
    final core = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            hx.domainRecovery.withValues(alpha: 0.85),
            hx.domainRecovery.withValues(alpha: 0.45),
          ],
        ),
      ),
    );

    Widget circle(double fullness) {
      final scale =
          SleepBreathingGuide.smallestScale +
          (1 - SleepBreathingGuide.smallestScale) * fullness;
      return Stack(
        alignment: Alignment.center,
        children: [
          Opacity(
            opacity: 0.4 + 0.6 * fullness,
            child: Transform.scale(
              scale: scale * 1.18,
              child: SizedBox.square(dimension: _size, child: halo),
            ),
          ),
          Transform.scale(
            key: const ValueKey('breathing-ring'),
            scale: scale,
            child: SizedBox.square(dimension: _size, child: core),
          ),
        ],
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final running = _stage == _Stage.running;
        final fullness = !running
            ? 0.0
            : still
            ? SleepBreathingGuide.stillFullness
            : BreathingCycle.fullnessAt(_elapsed);
        final (heading, line) = _words;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Room for the halo at its widest, so nothing is clipped.
            SizedBox.square(
              dimension: _size * 1.2,
              child: ExcludeSemantics(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    RepaintBoundary(child: circle(fullness)),
                    if (running)
                      Text(
                        '${BreathingCycle.secondsLeftAt(_elapsed)}',
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: HxSpace.x4),
            // Read out when it changes, which is once per part.
            Semantics(
              key: const ValueKey('breathing-words'),
              container: true,
              liveRegion: running || _stage == _Stage.done,
              label: '$heading. $line',
              child: ExcludeSemantics(
                child: Column(
                  children: [
                    Text(
                      heading,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: HxSpace.x1),
                    Text(
                      line,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: hx.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: HxSpace.x2),
            // Holds its line when empty, so the button does not jump.
            Text(
              running
                  ? 'Round ${BreathingCycle.roundAt(_elapsed)} of '
                        '${BreathingCycle.rounds}'
                  : '',
              style: muted,
            ),
            const SizedBox(height: HxSpace.x3),
            SizedBox(
              width: math.max(_size * 0.8, 160),
              child: running
                  ? OutlinedButton(onPressed: _stop, child: const Text('Stop'))
                  : FilledButton.tonal(
                      onPressed: _start,
                      child: const Text('Start'),
                    ),
            ),
            const SizedBox(height: HxSpace.x3),
            Text(
              'Light-headed? Stop and breathe normally.',
              textAlign: TextAlign.center,
              style: muted,
            ),
          ],
        );
      },
    );
  }
}
