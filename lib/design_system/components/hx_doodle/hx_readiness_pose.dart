import 'package:herculex/design_system/components/hx_doodle/hx_doodle_id.dart';

/// Which drawing greets you, by how ready you are. The cut-points are a
/// heuristic from the canvas examples (86, 64, 38); S3 may retune them.
enum HxReadinessPose {
  good(HxDoodleId.wakeUp),
  okay(HxDoodleId.coffee),
  rough(HxDoodleId.roughNight);

  const HxReadinessPose(this.doodle);

  final HxDoodleId doodle;

  /// [score] is 0–100. Out-of-range values are clamped; NaN is [okay].
  static HxReadinessPose fromScore(num score) {
    if (score.isNaN) return okay;
    if (score >= 75) return good;
    if (score >= 50) return okay;
    return rough;
  }
}
