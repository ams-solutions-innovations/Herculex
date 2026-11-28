import 'dart:ui';

/// Front or back of the body map.
enum BodySide { front, back }

/// Outline of one muscle (or a neutral body part) in figure units.
///
/// A figure is [BodyMapGeometry.figureWidth] × [BodyMapGeometry.figureHeight]
/// units with its centre line at x = 50. Paired shapes are drawn once, on the
/// left, and mirrored; [centered] shapes already span the centre line.
class BodyShape {
  const BodyShape(this.points, {this.muscle, this.centered = false});

  /// The muscle group (one of `MuscleRecoveryV3.groups`) this region colours,
  /// or null for a neutral part such as the head or hands.
  final String? muscle;
  final List<Offset> points;
  final bool centered;
}

/// The body map's drawing: a silhouette plus the 19 muscle groups the
/// recovery engine tracks, front and back.
///
/// Shapes are smoothed through their points (Catmull–Rom), so each is a
/// handful of anchor points rather than hand-tuned Bézier handles.
abstract final class BodyMapGeometry {
  static const double figureWidth = 100;
  static const double figureHeight = 220;

  static const _neck = [
    Offset(45.4, 21),
    Offset(54.6, 21),
    Offset(55.2, 26),
    Offset(56.6, 31.5),
    Offset(50, 32.5),
    Offset(43.4, 31.5),
    Offset(44.8, 26),
  ];

  /// Top centre, down the left side, to the crotch — mirrored for the right.
  static const _torsoHalf = [
    Offset(50, 29.5),
    Offset(44, 29.8),
    Offset(37.5, 32.2),
    Offset(31, 35),
    Offset(27.4, 38.6),
    Offset(26.8, 43.5),
    Offset(29.6, 48.8),
    Offset(34, 51),
    Offset(35.3, 58),
    Offset(36.2, 68),
    Offset(37, 80),
    Offset(37.4, 90),
    Offset(36, 98),
    Offset(34.6, 105),
    Offset(36.4, 110.5),
    Offset(42, 113.5),
    Offset(47.5, 113.8),
    Offset(50, 113),
  ];

  static const _arm = [
    Offset(27.2, 37.6),
    Offset(31.6, 39.4),
    Offset(33.8, 46),
    Offset(33.6, 55),
    Offset(32.2, 65),
    Offset(30.8, 74),
    Offset(29.8, 81),
    Offset(29.2, 89),
    Offset(27.6, 100),
    Offset(25.8, 111),
    Offset(25, 117.5),
    Offset(20.2, 117.5),
    Offset(19.6, 109),
    Offset(19.9, 98),
    Offset(21.2, 87),
    Offset(22.8, 79),
    Offset(23.3, 69),
    Offset(23.4, 58),
    Offset(23.6, 48),
    Offset(24.4, 41.2),
  ];

  static const _leg = [
    Offset(34.6, 104),
    Offset(40.5, 108),
    Offset(46.5, 111.2),
    Offset(49.2, 113.5),
    Offset(49, 122),
    Offset(47.8, 135),
    Offset(46.8, 148),
    Offset(46.2, 158),
    Offset(46.6, 167),
    Offset(46.8, 179),
    Offset(45.6, 193),
    Offset(44.4, 205),
    Offset(44, 210.5),
    Offset(39, 210.5),
    Offset(38.4, 202),
    Offset(37.2, 189),
    Offset(36.6, 177),
    Offset(37.4, 165),
    Offset(37.6, 158),
    Offset(36, 148),
    Offset(34.4, 135),
    Offset(33.8, 121),
    Offset(33.8, 110),
  ];

  static const _sideDelts = BodyShape(muscle: 'Side Delts', [
    Offset(30.2, 37.6),
    Offset(29.2, 44),
    Offset(30.2, 50),
    Offset(27.6, 49.6),
    Offset(25.3, 45.4),
    Offset(25.7, 40.4),
    Offset(27.6, 38),
  ]);

  static const _forearms = BodyShape(muscle: 'Forearms', [
    Offset(24.6, 80.2),
    Offset(29.4, 80.4),
    Offset(28.8, 88.6),
    Offset(27.2, 99),
    Offset(25.6, 110),
    Offset(21.4, 110.2),
    Offset(20.6, 100),
    Offset(21.4, 89.2),
    Offset(22.6, 83),
  ]);

  static const front = <BodyShape>[
    BodyShape(muscle: 'Neck', centered: true, [
      Offset(45.8, 22),
      Offset(54.2, 22),
      Offset(54.8, 26.5),
      Offset(55.8, 30.8),
      Offset(50, 31.8),
      Offset(44.2, 30.8),
      Offset(45.2, 26.5),
    ]),
    BodyShape(muscle: 'Traps', [
      Offset(44.6, 29.6),
      Offset(45.8, 31.6),
      Offset(40, 33.6),
      Offset(34.2, 35.4),
      Offset(32, 35.2),
      Offset(37.8, 32.4),
    ]),
    BodyShape(muscle: 'Front Delts', [
      Offset(33.8, 36.8),
      Offset(37.2, 38.6),
      Offset(37, 44),
      Offset(34.6, 49.6),
      Offset(31.4, 50.4),
      Offset(30.2, 45.2),
      Offset(31.2, 39.6),
    ]),
    _sideDelts,
    BodyShape(muscle: 'Chest', [
      Offset(38.4, 37.4),
      Offset(49.2, 37.8),
      Offset(49.3, 46),
      Offset(48.6, 53.4),
      Offset(45, 56.6),
      Offset(39.8, 56),
      Offset(36.6, 52.4),
      Offset(36.2, 45.6),
      Offset(37, 40.2),
    ]),
    BodyShape(muscle: 'Biceps', [
      Offset(28.8, 52.2),
      Offset(32.6, 51.6),
      Offset(33, 59),
      Offset(31.7, 68.4),
      Offset(29.4, 76.4),
      Offset(26.2, 76.6),
      Offset(24.6, 69),
      Offset(24.7, 59.6),
      Offset(26.4, 54),
    ]),
    _forearms,
    BodyShape(muscle: 'Abs', [
      Offset(44.8, 58.8),
      Offset(49.3, 59),
      Offset(49.3, 96.2),
      Offset(46.9, 98.8),
      Offset(44.2, 94),
      Offset(43.5, 82),
      Offset(43.6, 68.4),
    ]),
    BodyShape(muscle: 'Obliques', [
      Offset(37.4, 58.8),
      Offset(42.2, 60.2),
      Offset(42.4, 72),
      Offset(42.8, 84),
      Offset(43.3, 94.4),
      Offset(40.2, 98.4),
      Offset(37.2, 92),
      Offset(36.4, 78.4),
      Offset(36.2, 66.4),
    ]),
    BodyShape(muscle: 'Abductors', [
      Offset(34.9, 103.6),
      Offset(38.4, 104.9),
      Offset(38.2, 112),
      Offset(36.8, 121),
      Offset(35.1, 124),
      Offset(34.2, 115),
    ]),
    BodyShape(muscle: 'Quads', [
      Offset(39.4, 107.6),
      Offset(44.6, 111.2),
      Offset(46, 117.6),
      Offset(46.2, 130),
      Offset(45.4, 146),
      Offset(43.8, 155.4),
      Offset(40.6, 156.2),
      Offset(37.8, 151),
      Offset(36.4, 138),
      Offset(36, 126),
      Offset(37.4, 116),
    ]),
    BodyShape(muscle: 'Adductors', [
      Offset(46.9, 113.8),
      Offset(48.9, 115),
      Offset(48.6, 123.5),
      Offset(47.6, 133),
      Offset(46.8, 125),
      Offset(46.6, 118),
    ]),
    BodyShape(muscle: 'Calves', [
      Offset(38.6, 165.6),
      Offset(42, 163.6),
      Offset(45, 168.5),
      Offset(45.4, 180),
      Offset(44.2, 194),
      Offset(42.2, 203),
      Offset(40, 201.6),
      Offset(38.6, 190),
      Offset(37.8, 176),
    ]),
  ];

  static const back = <BodyShape>[
    BodyShape(muscle: 'Traps', [
      Offset(45, 28.8),
      Offset(49.3, 29.2),
      Offset(49.3, 64),
      Offset(46.6, 58.6),
      Offset(42.8, 48.6),
      Offset(37.6, 41.2),
      Offset(31.8, 37.4),
      Offset(36.8, 33.2),
    ]),
    BodyShape(muscle: 'Rear Delts', [
      Offset(33.8, 38.6),
      Offset(37.4, 41.8),
      Offset(36.4, 47),
      Offset(32.6, 50.4),
      Offset(30.2, 49.8),
      Offset(29.8, 43.4),
      Offset(31.2, 39.4),
    ]),
    _sideDelts,
    BodyShape(muscle: 'Triceps', [
      Offset(25.4, 52.6),
      Offset(30, 51.8),
      Offset(31.8, 58.6),
      Offset(31.2, 68),
      Offset(29.2, 77),
      Offset(25.8, 77.2),
      Offset(24.2, 69),
      Offset(24.4, 59),
    ]),
    _forearms,
    BodyShape(muscle: 'Lats', [
      Offset(36.8, 47.6),
      Offset(41.4, 49.4),
      Offset(43.8, 56),
      Offset(45.2, 64),
      Offset(45.2, 72),
      Offset(43.2, 80),
      Offset(39.4, 83),
      Offset(36.4, 72.6),
      Offset(35.3, 58),
    ]),
    BodyShape(muscle: 'Back', [
      Offset(46.6, 66.4),
      Offset(49.3, 66.8),
      Offset(49.3, 96.4),
      Offset(46.2, 97.8),
      Offset(44.9, 89),
      Offset(45.4, 78),
      Offset(46.2, 70),
    ]),
    BodyShape(muscle: 'Abductors', [
      Offset(34.6, 98.4),
      Offset(38.2, 96.6),
      Offset(37.4, 100.6),
      Offset(35.6, 106.6),
      Offset(34.4, 103.4),
    ]),
    BodyShape(muscle: 'Glutes', [
      Offset(38.2, 100),
      Offset(44.6, 98.4),
      Offset(49.3, 100.6),
      Offset(49.3, 114.6),
      Offset(46.4, 120.4),
      Offset(40.6, 120.8),
      Offset(36.4, 115.6),
      Offset(36.2, 107),
    ]),
    BodyShape(muscle: 'Hamstrings', [
      Offset(36.6, 123.4),
      Offset(41.4, 123.2),
      Offset(46.4, 123.8),
      Offset(46.8, 133.5),
      Offset(45.6, 147),
      Offset(43.4, 155.4),
      Offset(40.2, 155.6),
      Offset(37.6, 148),
      Offset(35.6, 135.4),
    ]),
    BodyShape(muscle: 'Adductors', [
      Offset(47.4, 118.8),
      Offset(49, 119.6),
      Offset(48.7, 128),
      Offset(47.8, 134.2),
      Offset(47.2, 127),
    ]),
    BodyShape(muscle: 'Calves', [
      Offset(37.8, 163.6),
      Offset(42.6, 161.8),
      Offset(45.6, 167.8),
      Offset(45.6, 180),
      Offset(44, 192),
      Offset(41.4, 197.2),
      Offset(38.8, 192.6),
      Offset(37.4, 180),
      Offset(37.1, 170),
    ]),
  ];

  /// Muscle regions for one side.
  static List<BodyShape> musclesFor(BodySide side) =>
      side == BodySide.front ? front : back;

  /// Lines across the abs that give the six-pack its segments.
  static const absLines = [68.4, 78.6, 88.0];

  /// The neutral body under the muscles, in figure units. Separate parts,
  /// painted one by one: merged into one path, the overlaps between parts
  /// of opposite winding would fill as holes.
  static List<Path> silhouetteParts() => [
    Path()..addOval(
      Rect.fromCenter(center: const Offset(50, 14.5), width: 16.4, height: 21),
    ),
    smoothClosed(_neck),
    smoothClosed(_mirrorHalf(_torsoHalf)),
    for (final mirrored in [false, true]) ...[
      smoothClosed(_side(_arm, mirrored)),
      smoothClosed(_side(_leg, mirrored)),
      Path()..addOval(
        Rect.fromCenter(
          center: _flip(const Offset(22.6, 123.5), mirrored),
          width: 7,
          height: 12.8,
        ),
      ),
      Path()..addOval(
        Rect.fromCenter(
          center: _flip(const Offset(41.6, 214.2), mirrored),
          width: 8.8,
          height: 6.6,
        ),
      ),
    ],
  ];

  /// Every coloured region on [side], as (muscle, path) in figure units.
  static List<(String, Path)> regions(BodySide side) => [
    for (final shape in musclesFor(side))
      if (shape.centered)
        (shape.muscle!, smoothClosed(shape.points))
      else ...[
        (shape.muscle!, smoothClosed(shape.points)),
        (shape.muscle!, smoothClosed(_side(shape.points, true))),
      ],
  ];

  static Offset _flip(Offset p, bool mirrored) =>
      mirrored ? Offset(figureWidth - p.dx, p.dy) : p;

  static List<Offset> _side(List<Offset> points, bool mirrored) =>
      mirrored ? [for (final p in points.reversed) _flip(p, true)] : points;

  /// A left half running from the top of the centre line to its bottom,
  /// closed into a whole shape with its mirror image.
  static List<Offset> _mirrorHalf(List<Offset> half) => [
    ...half,
    for (final p in half.reversed.skip(1).take(half.length - 2)) _flip(p, true),
  ];

  /// A closed Catmull–Rom curve through [points].
  static Path smoothClosed(List<Offset> points) {
    final n = points.length;
    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (var i = 0; i < n; i++) {
      final p0 = points[(i - 1 + n) % n];
      final p1 = points[i];
      final p2 = points[(i + 1) % n];
      final p3 = points[(i + 2) % n];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }
}
