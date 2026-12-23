import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';

/// The colour a stage is drawn in, on the ring and the timeline.
Color sleepStageColor(SleepStage stage, HxSleepStages stages) =>
    switch (stage) {
      SleepStage.deep => stages.deep,
      SleepStage.light => stages.light,
      SleepStage.rem => stages.rem,
      SleepStage.awake => stages.awake,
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
///
/// [reveal] draws the night round the clock in the order it happened, [pulse]
/// brings [pulseStage] forward for a moment, and [scrubAt] marks one moment
/// and lights the stretch it falls in. All three are optional: without them the
/// ring is drawn complete and still. A [plate] puts a disc under it, so it
/// stands clear of a tinted tile.
class SleepRing extends StatelessWidget {
  const SleepRing({
    super.key,
    required this.picture,
    required this.child,
    this.goalFraction = 0,
    this.size = 260,
    this.reveal,
    this.pulse,
    this.pulseStage,
    this.scrubAt,
    this.plate,
  });

  final NightPicture picture;

  /// Hours slept over the hours aimed for; only an untimed night uses it.
  final double goalFraction;
  final double size;

  /// 0 draws nothing, 1 the whole night.
  final Animation<double>? reveal;

  /// 0 to 1 and back to 0 while [pulseStage] is brought forward.
  final Animation<double>? pulse;
  final SleepStage? pulseStage;

  /// The moment being dragged over on the timeline.
  final DateTime? scrubAt;

  /// The disc under the ring, or null for a ring on the background.
  final Color? plate;

  /// What sits in the middle.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final track = context.hxTrack ?? hx.outlineVariant.withValues(alpha: 0.35);
    final tick = hx.onSurfaceVariant.withValues(alpha: 0.55);
    final marker = hx.onSurface;
    final stages = HxSleepStages.of(context);
    final animations = Listenable.merge([?reveal, ?pulse]);
    return SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: animations,
        child: Center(
          child: SizedBox(width: size * 0.66, child: child),
        ),
        builder: (context, child) => CustomPaint(
          painter: SleepRingPainter(
            picture: picture,
            goalFraction: goalFraction,
            track: track,
            tick: tick,
            progress: reveal?.value ?? 1,
            pulse: pulse?.value ?? 0,
            pulseStage: pulseStage,
            scrubAt: scrubAt,
            marker: marker,
            stages: stages,
            plate: plate,
          ),
          child: child,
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
    this.progress = 1,
    this.pulse = 0,
    this.pulseStage,
    this.scrubAt,
    this.marker,
    this.stages = HxSleepStages.standard,
    this.plate,
  });

  final NightPicture picture;
  final double goalFraction;
  final Color track;
  final Color tick;

  /// How much of the night is drawn, from bedtime on.
  final double progress;

  /// How far the stage in [pulseStage] is brought forward, 0 to 1.
  final double pulse;
  final SleepStage? pulseStage;
  final DateTime? scrubAt;
  final Color? marker;
  final HxSleepStages stages;
  final Color? plate;

  static const stroke = 20.0;

  /// How much of the plate shows round the ring.
  static const plateRim = 9.0;
  static const _gap = math.pi / 3;
  static const _start = math.pi / 2 + _gap / 2;
  static const _sweep = math.pi * 2 - _gap;

  /// The stretches the ring draws, as angles in radians and a colour.
  List<({double from, double sweep, Color color, SleepStage? stage})> get arcs {
    switch (picture) {
      case StagedNight(:final from, :final to, :final segments):
        return [
          for (final s in segments) _arc(from, to, s.from, s.to, s.stage),
        ];
      case TimedNight():
        return [
          (from: _start, sweep: _sweep, color: stages.light, stage: null),
        ];
      case UntimedNight():
        final filled = goalFraction.clamp(0.0, 1.0);
        return [
          if (filled > 0)
            (
              from: _start,
              sweep: _sweep * filled,
              color: stages.light,
              stage: null,
            ),
        ];
    }
  }

  ({double from, double sweep, Color color, SleepStage? stage}) _arc(
    DateTime nightFrom,
    DateTime nightTo,
    DateTime from,
    DateTime to,
    SleepStage stage,
  ) {
    final length = nightTo.difference(nightFrom).inSeconds;
    double at(DateTime t) => length <= 0
        ? 0
        : (t.difference(nightFrom).inSeconds / length).clamp(0.0, 1.0);
    return (
      from: _start + _sweep * at(from),
      sweep: _sweep * (at(to) - at(from)),
      color: sleepStageColor(stage, stages),
      stage: stage,
    );
  }

  /// The angle of [at] on the ring, or null with nothing to point at.
  double? _angleOf(DateTime? at) {
    if (at == null) return null;
    final night = switch (picture) {
      StagedNight(:final from, :final to) => (from, to),
      TimedNight(:final from, :final to) => (from, to),
      UntimedNight() => null,
    };
    if (night == null) return null;
    final length = night.$2.difference(night.$1).inSeconds;
    if (length <= 0) return null;
    final fraction = (at.difference(night.$1).inSeconds / length).clamp(
      0.0,
      1.0,
    );
    return _start + _sweep * fraction;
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
    final rim = plate == null ? 0.0 : plateRim;
    final radius = size.shortestSide / 2 - rim - stroke / 2;
    if (plate case final fill?) {
      canvas.drawCircle(centre, size.shortestSide / 2, Paint()..color = fill);
    }
    final box = Rect.fromCircle(center: centre, radius: radius);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    canvas.drawArc(box, _start, _sweep, false, line..color = track);

    // Drawn round the clock: nothing past the angle the reveal has reached.
    final reached = _sweep * progress.clamp(0.0, 1.0);
    final scrubAngle = _angleOf(scrubAt);
    final pulsing = pulseStage != null && pulse > 0;
    for (final arc in arcs) {
      final drawn = math.min(arc.sweep, reached - (arc.from - _start));
      if (drawn <= 0) continue;
      var alpha = 1.0;
      if (pulsing && arc.stage != pulseStage) alpha = 1 - 0.65 * pulse;
      if (scrubAngle != null &&
          !(scrubAngle >= arc.from && scrubAngle <= arc.from + arc.sweep)) {
        alpha = math.min(alpha, 0.35);
      }
      canvas.drawArc(
        box,
        arc.from,
        drawn,
        false,
        line..color = arc.color.withValues(alpha: arc.color.a * alpha),
      );
    }
    if (scrubAngle != null) {
      final dot =
          centre + Offset(math.cos(scrubAngle), math.sin(scrubAngle)) * radius;
      canvas.drawCircle(dot, stroke / 2 + 2, Paint()..color = marker ?? tick);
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
      old.tick != tick ||
      old.progress != progress ||
      old.pulse != pulse ||
      old.pulseStage != pulseStage ||
      old.scrubAt != scrubAt ||
      old.marker != marker ||
      old.stages != stages ||
      old.plate != plate;
}
