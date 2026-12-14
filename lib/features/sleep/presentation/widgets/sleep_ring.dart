import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// The colour a stage is drawn in, on the ring and the timeline.
Color sleepStageColor(SleepStage stage) => switch (stage) {
  SleepStage.deep => HxSleepStages.deep,
  SleepStage.light => HxSleepStages.light,
  SleepStage.rem => HxSleepStages.rem,
  SleepStage.awake => HxSleepStages.awake,
};

/// The name a stage is written as.
String sleepStageName(SleepStage stage) => switch (stage) {
  SleepStage.deep => 'Deep',
  SleepStage.light => 'Light',
  SleepStage.rem => 'REM',
  SleepStage.awake => 'Awake',
};

/// The night as a ring that runs from bedtime to wake-up, with a gap at the
/// bottom. A staged night is coloured by stage, a timed one is one colour, and
/// an untimed one fills as far as the hours reach toward [goalFraction].
class SleepRing extends StatelessWidget {
  const SleepRing({
    super.key,
    required this.picture,
    required this.child,
    this.goalFraction = 0,
    this.size = 260,
  });

  final NightPicture picture;

  /// Hours slept over the hours aimed for; only an untimed night uses it.
  final double goalFraction;
  final double size;

  /// What sits in the middle.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: SleepRingPainter(
          picture: picture,
          goalFraction: goalFraction,
          track: hx.outlineVariant.withValues(alpha: 0.35),
          tick: hx.onSurfaceVariant.withValues(alpha: 0.55),
        ),
        child: Center(
          child: SizedBox(width: size * 0.66, child: child),
        ),
      ),
    );
  }
}

/// The ring itself. Public so a test can ask it what it drew.
class SleepRingPainter extends CustomPainter {
  const SleepRingPainter({
    required this.picture,
    required this.goalFraction,
    required this.track,
    required this.tick,
  });

  final NightPicture picture;
  final double goalFraction;
  final Color track;
  final Color tick;

  static const stroke = 20.0;
  static const _gap = math.pi / 3;
  static const _start = math.pi / 2 + _gap / 2;
  static const _sweep = math.pi * 2 - _gap;

  /// The stretches the ring draws, as angles in radians and a colour.
  List<({double from, double sweep, Color color})> get arcs {
    switch (picture) {
      case StagedNight(:final from, :final to, :final segments):
        return [
          for (final s in segments)
            _arc(from, to, s.from, s.to, sleepStageColor(s.stage)),
        ];
      case TimedNight():
        return [(from: _start, sweep: _sweep, color: HxSleepStages.light)];
      case UntimedNight():
        final filled = goalFraction.clamp(0.0, 1.0);
        return [
          if (filled > 0)
            (from: _start, sweep: _sweep * filled, color: HxSleepStages.light),
        ];
    }
  }

  static ({double from, double sweep, Color color}) _arc(
    DateTime nightFrom,
    DateTime nightTo,
    DateTime from,
    DateTime to,
    Color color,
  ) {
    final length = nightTo.difference(nightFrom).inSeconds;
    double at(DateTime t) => length <= 0
        ? 0
        : (t.difference(nightFrom).inSeconds / length).clamp(0.0, 1.0);
    return (
      from: _start + _sweep * at(from),
      sweep: _sweep * (at(to) - at(from)),
      color: color,
    );
  }

  /// The whole hours inside the night, where the ticks go.
  static List<DateTime> hourTicks(DateTime from, DateTime to) => [
    for (
      var t = DateTime(from.year, from.month, from.day, from.hour + 1);
      t.isBefore(to);
      t = t.add(const Duration(hours: 1))
    )
      t,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - stroke / 2;
    final box = Rect.fromCircle(center: centre, radius: radius);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    canvas.drawArc(box, _start, _sweep, false, line..color = track);
    for (final arc in arcs) {
      canvas.drawArc(box, arc.from, arc.sweep, false, line..color = arc.color);
    }

    final night = switch (picture) {
      StagedNight(:final from, :final to) => (from, to),
      TimedNight(:final from, :final to) => (from, to),
      UntimedNight() => null,
    };
    if (night == null) return;
    final (from, to) = night;
    final paint = Paint()
      ..color = tick
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final length = to.difference(from).inSeconds;
    if (length <= 0) return;
    for (final hour in hourTicks(from, to)) {
      final angle = _start + _sweep * hour.difference(from).inSeconds / length;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final inner = radius - stroke / 2 - 4;
      // A longer tick every other hour, on the even ones.
      final reach = hour.hour.isEven ? 7.0 : 3.5;
      canvas.drawLine(
        centre + direction * inner,
        centre + direction * (inner - reach),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(SleepRingPainter old) =>
      old.picture != picture ||
      old.goalFraction != goalFraction ||
      old.track != track ||
      old.tick != tick;
}
