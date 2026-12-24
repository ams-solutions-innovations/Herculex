import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The Sage layout of a number-led card: one drawing, one label, one big
/// number, one line under it. The card around it owns the tint and the tap.
///
/// It lays itself out for the slot: stacked in a half card, side by side in a
/// full one, and a single row in a pill stack, whose height is fixed.
class BlockFigure extends StatelessWidget {
  const BlockFigure({
    super.key,
    required this.doodle,
    required this.label,
    required this.value,
    this.hint,
    this.progress,
    this.progressColor,
    this.action,
  });

  final HxDoodleId doodle;
  final String label;
  final String value;
  final String? hint;

  /// 0 to 1. Null draws no bar: an empty bar reads as a measured zero.
  final double? progress;
  final Color? progressColor;
  final Widget? action;

  static const double _compactWidth = 220;
  static const double _rowHeight = 110;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
    return LayoutBuilder(
      builder: (context, box) {
        if (box.hasBoundedHeight && box.maxHeight < _rowHeight) {
          return _row(context, box.maxHeight);
        }
        final figure = box.maxWidth < _compactWidth
            ? _compact(context, big ? 40 : 52)
            : _wide(context, big ? 40 : 64);
        if (!box.hasBoundedHeight) return figure;
        // A stack has a fixed height: shrink rather than overflow it.
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(width: box.maxWidth, child: figure),
        );
      },
    );
  }

  Widget _compact(BuildContext context, double drawing) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (context.hxLook.showsDoodles || action != null) ...[
        Row(
          mainAxisAlignment: context.hxLook.showsDoodles
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.end,
          children: [
            if (context.hxLook.showsDoodles) HxDoodle(doodle, size: drawing),
            ?action,
          ],
        ),
        const SizedBox(height: HxSpace.x2),
      ],
      ..._text(context),
      ?_bar(context),
    ],
  );

  Widget _wide(BuildContext context, double drawing) => Row(
    children: [
      if (context.hxLook.showsDoodles) ...[
        HxDoodle(doodle, size: drawing),
        const SizedBox(width: HxSpace.x4),
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [..._text(context), ?_bar(context)],
        ),
      ),
      if (action != null) ...[const SizedBox(width: HxSpace.x2), action!],
    ],
  );

  Widget _row(BuildContext context, double height) => Row(
    children: [
      if (context.hxLook.showsDoodles) ...[
        HxDoodle(doodle, size: height.clamp(0, 44)),
        const SizedBox(width: HxSpace.x3),
      ],
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: _text(context),
              ),
            ),
          ),
        ),
      ),
      if (action != null) ...[const SizedBox(width: HxSpace.x2), action!],
    ],
  );

  List<Widget> _text(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final hx = context.hx;
    return [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.labelSmall?.copyWith(
          color: hx.secondary,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
        ),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          value,
          maxLines: 1,
          style: theme.headlineMedium?.copyWith(
            color: hx.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (hint != null)
        Text(
          hint!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.bodySmall?.copyWith(color: hx.secondary),
        ),
    ];
  }

  Widget? _bar(BuildContext context) {
    final progress = this.progress;
    if (progress == null) return null;
    final hx = context.hx;
    return Padding(
      padding: const EdgeInsets.only(top: HxSpace.x2),
      child: LinearProgressIndicator(
        value: progress.clamp(0.0, 1.0),
        minHeight: 6,
        borderRadius: BorderRadius.circular(99),
        backgroundColor: context.hxTrack,
        color: progressColor ?? hx.primary,
      ),
    );
  }
}
