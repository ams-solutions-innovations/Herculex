import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_colors.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_id.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

export 'hx_doodle/hx_doodle_id.dart';
export 'hx_doodle/hx_readiness_pose.dart';

/// One hand-drawn figure from the Sage drawing kit, recoloured from the
/// current palette (ink, paper, blob). Decorative unless [semanticLabel] is
/// given: a figure next to a title is skipped by screen readers.
class HxDoodle extends StatelessWidget {
  const HxDoodle(
    this.id, {
    super.key,
    this.size = 120,
    this.semanticLabel,
    this.onBrightFill = false,
  });

  final HxDoodleId id;
  final double size;
  final String? semanticLabel;

  /// For a fill that is bright at night too (the yellow greeting card): keeps
  /// the day colours, so the ink stays dark.
  final bool onBrightFill;

  @override
  Widget build(BuildContext context) {
    final colors = onBrightFill
        ? HxDoodleColors.of(
            HxColors.of(
              Brightness.light,
              AppColorTheme.classicBlue,
              HxDesign.sage,
            ),
            Brightness.light,
          )
        : HxDoodleColors.of(context.hx, Theme.of(context).brightness);
    return SvgPicture.asset(
      id.asset,
      width: size,
      height: size,
      colorMapper: colors,
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
