import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

export 'hx_doodle/hx_doodle_id.dart';

/// The picture on an empty state. Standard keeps the plain [icon]; looks that
/// show doodles (Sage) draw [doodle] instead.
class HxEmptyFigure extends StatelessWidget {
  const HxEmptyFigure({
    super.key,
    required this.doodle,
    required this.icon,
    this.iconSize = 48,
    this.iconColor,
    this.size = 112,
  });

  final HxDoodleId doodle;
  final IconData icon;
  final double iconSize;
  final Color? iconColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (context.hxLook.showsDoodles) return HxDoodle(doodle, size: size);
    return Icon(icon, size: iconSize, color: iconColor);
  }
}
