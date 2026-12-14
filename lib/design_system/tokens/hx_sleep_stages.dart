import 'package:flutter/widgets.dart';

/// The four sleep stage colours, from the Sleep canvas. They are data colours,
/// so they stay the same in every theme and a night reads the same everywhere.
abstract final class HxSleepStages {
  static const Color deep = Color(0xFF5B3FE0);
  static const Color light = Color(0xFFA493FF);
  static const Color rem = Color(0xFF5CD0FF);
  static const Color awake = Color(0xFFFFB547);
}
