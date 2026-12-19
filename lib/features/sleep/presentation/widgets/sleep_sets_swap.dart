import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';

/// A set count that changes in front of you: "4 sets" lifts away and "3 sets"
/// settles in, in 0.45 s. Only a transform and an opacity move. When the phone
/// asks for no motion, or nothing changed, it shows the end state at once.
class SleepSetsSwap extends StatelessWidget {
  const SleepSetsSwap({
    super.key,
    required this.from,
    required this.to,
    this.style,
  });

  /// The count before the change.
  final int from;

  /// The count now.
  final int to;
  final TextStyle? style;

  static String label(int sets) => setsLabel(sets);

  @override
  Widget build(BuildContext context) {
    final textStyle =
        style ??
        Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800);
    return HxReveal(
      // A new change plays again.
      key: ValueKey('$from>$to'),
      animate: from != to,
      duration: HxMotion.slower,
      builder: (context, t, _) {
        if (t >= 1 || from == to) return Text(label(to), style: textStyle);
        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            Opacity(
              opacity: 1 - t,
              child: Transform.translate(
                offset: Offset(0, -10 * t),
                child: Text(label(from), style: textStyle),
              ),
            ),
            Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - t)),
                child: Text(label(to), style: textStyle),
              ),
            ),
          ],
        );
      },
    );
  }
}
