import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/breathing_cycle.dart';

/// A circle that swells over 4 seconds and settles over 6, with a one-line cue
/// under it. It is the app's only looping animation, so it is careful to stop:
/// when the screen is left (the controller is disposed), when the app goes to
/// the background, and when the phone asks for no motion.
///
/// Only a transform and an opacity change, so nothing is laid out again.
class SleepBreathingGuide extends StatefulWidget {
  const SleepBreathingGuide({super.key});

  /// The smallest the circle gets, as a share of its full size.
  static const smallestScale = 0.6;

  /// The size the circle sits at when it does not move.
  static const stillFullness = 0.5;

  /// What the cue says when nothing moves.
  static const stillCue = 'In for 4, out for 6';

  @override
  State<SleepBreathingGuide> createState() => _SleepBreathingGuideState();
}

class _SleepBreathingGuideState extends State<SleepBreathingGuide>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _size = 240.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BreathingCycle.length,
  );
  final ValueNotifier<BreathPhase> _phase = ValueNotifier(BreathPhase.inhale);
  bool _inForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_followPhase);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    _sync();
  }

  /// Runs the loop only while the app is in front and motion is welcome.
  void _sync() {
    final shouldRun = _inForeground && !HxMotion.isReduced(context);
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  void _followPhase() {
    _phase.value = BreathingCycle.phaseAt(
      BreathingCycle.length * _controller.value,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final reduced = HxMotion.isReduced(context);
    final cueStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: hx.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );

    // Built once: the loop moves these, it never rebuilds them.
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
            scale: scale,
            child: SizedBox.square(dimension: _size, child: core),
          ),
        ],
      );
    }

    return Semantics(
      label: 'Breathing guide. Breathe in for 4 seconds, then out for 6.',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Room for the halo at its widest, so nothing is clipped or moved.
          SizedBox.square(
            dimension: _size * 1.2,
            child: RepaintBoundary(
              child: reduced
                  ? Center(child: circle(SleepBreathingGuide.stillFullness))
                  : AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) => Center(
                        child: circle(
                          BreathingCycle.fullnessAt(
                            BreathingCycle.length * _controller.value,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 24),
          if (reduced)
            Text(SleepBreathingGuide.stillCue, style: cueStyle)
          else
            ValueListenableBuilder<BreathPhase>(
              valueListenable: _phase,
              builder: (context, phase, _) => Text(
                phase == BreathPhase.inhale ? 'Breathe in' : 'Breathe out',
                style: cueStyle,
              ),
            ),
        ],
      ),
    );
  }
}
