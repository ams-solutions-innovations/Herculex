import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/muscle_load_map.dart';
import 'package:herculex/features/analytics/presentation/widgets/body_map_geometry.dart';

/// Front and back body figures with each muscle group tinted by its load.
///
/// Muscles missing from [loads], or at zero intensity, keep the resting tone.
/// A tap on a muscle reports it through [onMuscleTap].
class MuscleBodyMap extends StatelessWidget {
  const MuscleBodyMap({
    super.key,
    required this.loads,
    this.selected,
    this.onMuscleTap,
    this.semanticLabel,
  });

  final Map<String, MuscleLoad> loads;

  /// Outlined on top of its fill, so a tapped muscle is easy to find again.
  final String? selected;
  final ValueChanged<String>? onMuscleTap;
  final String? semanticLabel;

  /// Space between the two figures, in figure units.
  static const gap = 18.0;

  /// Both figures plus the gap, in figure units.
  static const mapWidth = BodyMapGeometry.figureWidth * 2 + gap;

  static final _silhouette = BodyMapGeometry.silhouetteParts();
  static final _regions = {
    for (final side in BodySide.values) side: BodyMapGeometry.regions(side),
  };

  /// The muscle under [position] on a map laid out [width] pixels wide.
  static String? muscleAt(Offset position, double width) {
    final scale = width / mapWidth;
    if (scale <= 0) return null;
    final x = position.dx / scale;
    final onBack = x > BodyMapGeometry.figureWidth + gap / 2;
    final local = Offset(
      onBack ? x - (BodyMapGeometry.figureWidth + gap) : x,
      position.dy / scale,
    );
    final regions = _regions[onBack ? BodySide.back : BodySide.front]!;
    // Last painted wins, as it does on screen.
    for (final (muscle, path) in regions.reversed) {
      if (path.contains(local)) return muscle;
    }
    return null;
  }

  /// A muscle trained at [intensity] (0…1): heat from warning to danger,
  /// laid over the resting tone so light work still reads as light.
  static Color fillFor(HxColors hx, double intensity) {
    final rest = restColor(hx);
    if (intensity <= 0) return rest;
    final t = intensity.clamp(0.0, 1.0);
    final heat = Color.lerp(hx.warning, hx.danger, t)!;
    return Color.lerp(rest, heat, 0.5 + 0.5 * t)!;
  }

  /// An untrained muscle.
  static Color restColor(HxColors hx) => Color.alphaBlend(
    hx.onSurface.withValues(alpha: hx.isDark ? 0.17 : 0.13),
    hx.surfaceContainerLowest,
  );

  /// The body around the muscles.
  static Color bodyColor(HxColors hx) => Color.alphaBlend(
    hx.onSurface.withValues(alpha: hx.isDark ? 0.08 : 0.06),
    hx.surfaceContainerLowest,
  );

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      label: semanticLabel,
      image: true,
      child: AspectRatio(
        aspectRatio: mapWidth / BodyMapGeometry.figureHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: onMuscleTap == null
                  ? null
                  : (details) {
                      final muscle = muscleAt(details.localPosition, width);
                      if (muscle != null) onMuscleTap!(muscle);
                    },
              child: CustomPaint(
                size: constraints.biggest,
                painter: _BodyMapPainter(
                  fills: {
                    for (final muscle in loads.keys)
                      muscle: fillFor(hx, loads[muscle]!.intensity),
                  },
                  rest: restColor(hx),
                  body: bodyColor(hx),
                  selected: selected,
                  selectedColor: hx.onSurface,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BodyMapPainter extends CustomPainter {
  _BodyMapPainter({
    required this.fills,
    required this.rest,
    required this.body,
    required this.selected,
    required this.selectedColor,
  });

  final Map<String, Color> fills;
  final Color rest;
  final Color body;
  final String? selected;
  final Color selectedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / MuscleBodyMap.mapWidth;
    final bodyPaint = Paint()..color = body;
    final fill = Paint();
    final seam = Paint()
      ..color = body
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final outline = Paint()
      ..color = selectedColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round;

    for (final side in BodySide.values) {
      canvas
        ..save()
        ..scale(scale);
      if (side == BodySide.back) {
        canvas.translate(BodyMapGeometry.figureWidth + MuscleBodyMap.gap, 0);
      }
      for (final part in MuscleBodyMap._silhouette) {
        canvas.drawPath(part, bodyPaint);
      }
      final regions = MuscleBodyMap._regions[side]!;
      for (final (muscle, path) in regions) {
        fill.color = fills[muscle] ?? rest;
        canvas.drawPath(path, fill);
        if (muscle == 'Abs') _drawAbSegments(canvas, path, seam);
      }
      for (final (muscle, path) in regions) {
        if (muscle == selected) canvas.drawPath(path, outline);
      }
      canvas.restore();
    }
  }

  /// The six-pack lines, clipped to the abs so they never spill over.
  void _drawAbSegments(Canvas canvas, Path abs, Paint seam) {
    canvas
      ..save()
      ..clipPath(abs);
    for (final y in BodyMapGeometry.absLines) {
      canvas.drawLine(Offset(40, y), Offset(60, y), seam);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BodyMapPainter old) =>
      old.rest != rest ||
      old.body != body ||
      old.selected != selected ||
      old.selectedColor != selectedColor ||
      !_sameFills(old.fills);

  bool _sameFills(Map<String, Color> other) {
    if (other.length != fills.length) return false;
    for (final entry in fills.entries) {
      if (other[entry.key] != entry.value) return false;
    }
    return true;
  }
}
