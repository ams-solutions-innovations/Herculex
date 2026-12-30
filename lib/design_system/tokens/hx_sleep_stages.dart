import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';
import 'package:herculex/design_system/tokens/hx_look.dart';

/// The four sleep stage colours, from the Sleep canvas. They are data colours,
/// so every Standard theme shares one set and a night reads the same in all of
/// them. Sage has its own set for the light page and one for night.
@immutable
class HxSleepStages {
  const HxSleepStages({
    required this.deep,
    required this.light,
    required this.rem,
    required this.awake,
  });

  final Color deep;
  final Color light;
  final Color rem;
  final Color awake;

  static const HxSleepStages standard = HxSleepStages(
    deep: Color(0xFF5B3FE0),
    light: Color(0xFFA493FF),
    rem: Color(0xFF5CD0FF),
    awake: Color(0xFFFFB547),
  );

  static const HxSleepStages sageDay = HxSleepStages(
    deep: Color(0xFF2E1A80),
    light: Color(0xFFB7A6F5),
    rem: Color(0xFF6B4FD0),
    awake: Color(0xFFF25C05),
  );

  static const HxSleepStages sageNight = HxSleepStages(
    deep: Color(0xFFD0C2FF),
    light: Color(0xFF5A43B8),
    rem: Color(0xFF8F76E8),
    awake: Color(0xFFFF8A3D),
  );

  static const HxSleepStages inkDay = HxSleepStages(
    deep: Color(0xFF2556B8),
    light: Color(0xFFC9D6F6),
    rem: Color(0xFF7AA0EA),
    awake: Color(0xFFE3A21F),
  );

  static const HxSleepStages inkNight = HxSleepStages(
    deep: Color(0xFF93B4F5),
    light: Color(0xFF2F4374),
    rem: Color(0xFF5B7FCC),
    awake: Color(0xFFF2BD55),
  );

  static const HxSleepStages frostDay = HxSleepStages(
    deep: Color(0xFF0D3533),
    light: Color(0xFF7FA6B5),
    rem: Color(0xFF2F6F80),
    awake: Color(0xFFF07A2B),
  );

  static const HxSleepStages frostNight = HxSleepStages(
    deep: Color(0xFFFFFFFF),
    light: Color(0xFF7FA6B5),
    rem: Color(0xFFB9D3DC),
    awake: Color(0xFFF07A2B),
  );

  static HxSleepStages of(BuildContext context) {
    if (!context.hxLook.design.isSimplified) return standard;
    final dark = context.hx.isDark;
    if (context.hxLook.design == HxDesign.ink) return dark ? inkNight : inkDay;
    if (context.hxLook.design == HxDesign.frost) {
      return dark ? frostNight : frostDay;
    }
    return dark ? sageNight : sageDay;
  }
}
