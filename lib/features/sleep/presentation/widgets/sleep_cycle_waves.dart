import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';

/// Seven sleep cycles from falling asleep, drawn as waves, with a handle on
/// the time the alarm goes off. The waves up to the handle are lit.
///
/// Dragging the handle snaps it to the end of a cycle, with a light haptic as
/// it lands; anywhere else it moves in five-minute steps. Nothing here
/// animates, so there is no motion to reduce. Without [onChanged] the handle
/// cannot be moved.
class SleepCycleWaves extends StatefulWidget {
  const SleepCycleWaves({
    super.key,
    required this.asleepAt,
    required this.alarm,
    required this.use24h,
    this.warn = false,
    this.onChanged,
  });

  /// When sleep starts: the left edge.
  final DateTime asleepAt;

  /// Where the handle is.
  final DateTime alarm;
  final bool use24h;

  /// Light the waves in the warning colour: the time cuts a cycle.
  final bool warn;
  final ValueChanged<DateTime>? onChanged;

  /// The shortest and longest night the handle can be dragged to.
  static const minMinutes =
      WakeTimeParams.minCycles * WakeTimeParams.cycleMinutes;
  static const maxMinutes =
      WakeTimeParams.maxCycles * WakeTimeParams.cycleMinutes;

  @override
  State<SleepCycleWaves> createState() => _SleepCycleWavesState();
}

class _SleepCycleWavesState extends State<SleepCycleWaves> {
  /// The cycle the handle last snapped to, so the haptic fires once on
  /// arriving rather than on every move while it stays there.
  int? _snappedTo;

  int get _minutes => widget.alarm
      .difference(widget.asleepAt)
      .inMinutes
      .clamp(SleepCycleWaves.minMinutes, SleepCycleWaves.maxMinutes);

  void _moveTo(double dx, double width) {
    final onChanged = widget.onChanged;
    if (onChanged == null || width <= 0) return;
    final raw = (dx.clamp(0, width) / width * SleepCycleWaves.maxMinutes)
        .round();
    final snap = snapWakeMinutes(
      raw,
      minMinutes: SleepCycleWaves.minMinutes,
      maxMinutes: SleepCycleWaves.maxMinutes,
    );
    if (snap.cycleEnd != null && snap.cycleEnd != _snappedTo) {
      Haptics.selection();
    }
    _snappedTo = snap.cycleEnd;
    onChanged(widget.asleepAt.add(Duration(minutes: snap.minutes)));
  }

  /// A step for the screen reader and the keyboard: five minutes, no snap.
  void _step(int delta) {
    final minutes = (_minutes + delta).clamp(
      SleepCycleWaves.minMinutes,
      SleepCycleWaves.maxMinutes,
    );
    widget.onChanged?.call(widget.asleepAt.add(Duration(minutes: minutes)));
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final accent = widget.warn ? hx.warning : hx.domainRecovery;
    final editable = widget.onChanged != null;

    return Semantics(
      container: true,
      slider: editable,
      label: 'Alarm time',
      value: clockText(widget.alarm, use24h: widget.use24h),
      increasedValue: clockText(
        widget.alarm.add(const Duration(minutes: 5)),
        use24h: widget.use24h,
      ),
      decreasedValue: clockText(
        widget.alarm.subtract(const Duration(minutes: 5)),
        use24h: widget.use24h,
      ),
      onIncrease: editable ? () => _step(5) : null,
      onDecrease: editable ? () => _step(-5) : null,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _moveTo(d.localPosition.dx, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _moveTo(d.localPosition.dx, box.maxWidth),
            child: SizedBox(
              height: 92,
              width: double.infinity,
              child: CustomPaint(
                painter: _WavesPainter(
                  minutes: _minutes,
                  lit: accent,
                  track: hx.outlineVariant.withValues(alpha: 0.45),
                  handle: accent,
                  onHandle: hx.onPrimary,
                  showHandle: editable,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter({
    required this.minutes,
    required this.lit,
    required this.track,
    required this.handle,
    required this.onHandle,
    required this.showHandle,
  });

  final int minutes;
  final Color lit;
  final Color track;
  final Color handle;
  final Color onHandle;
  final bool showHandle;

  static const _cycles = WakeTimeParams.maxCycles;
  static const _handleRadius = 9.0;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 14;
    final top = _handleRadius + 6;
    final cycleWidth = size.width / _cycles;
    final handleX = size.width * minutes / SleepCycleWaves.maxMinutes;

    final waves = Path();
    for (var i = 0; i < _cycles; i++) {
      final x0 = i * cycleWidth;
      waves.moveTo(x0, base);
      for (var s = 1; s <= 24; s++) {
        final t = s / 24;
        // Each cycle rises, holds and falls once; a little deeper in the
        // first cycles, as sleep is.
        final depth = 1 - 0.12 * i;
        waves.lineTo(
          x0 + cycleWidth * t,
          base - (base - top) * depth * math.sin(math.pi * t),
        );
      }
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(waves, stroke..color = track);

    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, handleX, size.height))
      ..drawPath(waves, stroke..color = lit)
      ..restore();

    // The end of each cycle.
    final tick = Paint()..color = track;
    for (var i = 1; i <= _cycles; i++) {
      final x = i * cycleWidth;
      final reached = x <= handleX + 0.5;
      canvas.drawCircle(
        Offset(x - (i == _cycles ? 2 : 0), base),
        reached ? 3 : 2.5,
        tick..color = reached ? lit : track,
      );
    }

    if (!showHandle) return;
    canvas
      ..drawLine(
        Offset(handleX, top),
        Offset(handleX, base),
        Paint()
          ..color = handle
          ..strokeWidth = 2,
      )
      ..drawCircle(
        Offset(handleX, top - 2),
        _handleRadius,
        Paint()..color = handle,
      )
      ..drawCircle(Offset(handleX, top - 2), 3, Paint()..color = onHandle);
  }

  @override
  bool shouldRepaint(_WavesPainter old) =>
      old.minutes != minutes ||
      old.lit != lit ||
      old.track != track ||
      old.showHandle != showHandle;
}
