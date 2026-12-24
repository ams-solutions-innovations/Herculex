import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A figure whose changed digits roll into place. It takes the formatted
/// string, so separators and units stay as the caller wrote them.
///
/// It only draws: the value is already saved by the time it arrives here.
/// Standard, and reduced motion, show the new value at once.
class HxRollingNumber extends StatefulWidget {
  const HxRollingNumber(
    this.text, {
    super.key,
    this.style,
    this.semanticsLabel,
  });

  final String text;
  final TextStyle? style;
  final String? semanticsLabel;

  static const duration = Duration(milliseconds: 520);
  static const curve = Cubic(0.2, 0.8, 0.2, 1);

  @override
  State<HxRollingNumber> createState() => _HxRollingNumberState();
}

class _HxRollingNumberState extends State<HxRollingNumber>
    with SingleTickerProviderStateMixin {
  // Made up front: most numbers never roll, and dispose must not be the first
  // to ask for it.
  late final AnimationController _roll;

  @override
  void initState() {
    super.initState();
    _roll = AnimationController(vsync: this, duration: HxRollingNumber.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          setState(() => _from = null);
        }
      });
  }

  /// What is rolling away; null when nothing moves.
  String? _from;

  bool get _moves =>
      context.hxLook.livingMotion && !HxMotion.isReduced(context);

  @override
  void didUpdateWidget(HxRollingNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text) return;
    if (!_moves) {
      _roll.stop();
      _from = null;
      return;
    }
    _from = oldWidget.text;
    _roll.forward(from: 0);
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Standard is left exactly as it was.
    final style = !context.hxLook.livingMotion
        ? widget.style
        : (widget.style ?? const TextStyle()).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          );
    final from = _from;
    if (from == null || !_moves) {
      return Text(
        widget.text,
        style: style,
        semanticsLabel: widget.semanticsLabel,
      );
    }
    return Semantics(
      label: widget.semanticsLabel ?? widget.text,
      child: ExcludeSemantics(
        // Never wider than the room it has, whatever is leaving.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: AnimatedBuilder(
            animation: _roll,
            builder: (context, _) => _digits(
              from,
              HxRollingNumber.curve.transform(_roll.value),
              style,
            ),
          ),
        ),
      ),
    );
  }

  /// Characters are matched from the right, so units stay under units.
  Widget _digits(String from, double t, TextStyle? style) {
    final was = from.split('');
    final now = widget.text.split('');
    final length = was.length > now.length ? was.length : now.length;
    final cells = <Widget>[];
    for (var right = length - 1; right >= 0; right--) {
      final a = right < was.length ? was[was.length - 1 - right] : null;
      final b = right < now.length ? now[now.length - 1 - right] : null;
      if (a == b) {
        cells.add(Text(b!, style: style));
        continue;
      }
      Widget cell = ClipRect(
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (a != null)
              FractionalTranslation(
                translation: Offset(0, -t),
                child: Text(a, style: style),
              ),
            if (b != null)
              FractionalTranslation(
                translation: Offset(0, 1 - t),
                child: Text(b, style: style),
              ),
          ],
        ),
      );
      // A column that appears or goes opens or closes as it rolls.
      if (a == null || b == null) {
        cell = ClipRect(
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: a == null ? t : 1 - t,
            heightFactor: 1,
            child: cell,
          ),
        );
      }
      cells.add(KeyedSubtree(key: ValueKey('hx-roll-$right'), child: cell));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: cells);
  }
}
