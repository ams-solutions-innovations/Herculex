part of '../in_app_notification_overlay.dart';

const _kCircleSize = 38.0;
const _kPillHeight = 56.0;
const _kPillPadding = 9.0;
const _kContentGap = 10.0;
const _kTrailingPadding = 6.0;
const _kMinWidth =
    _kCircleSize + _kPillPadding * 2; // == 56.0, collapsed circle

/// Lines a message may wrap to before it is ellipsised. Three fit any
/// sentence the app shows; past that it should be a dialog, not a notice.
const _kMaxValueLines = 3;

/// Corner radius once the pill wraps: the same curve as the one-line pill's
/// ends, so a wrapped notice reads as the same object grown taller.
const _kWrappedRadius = _kPillHeight / 2;

// height:1.0 keeps the two text lines within the pill's fixed 38px content
// area (56px pill height minus 9px top/bottom padding) despite these
// variable fonts' generous default line-height metrics. Colours come from the
// [NotificationPalette] at build time.
TextStyle _labelStyle(BuildContext context) => TextStyle(
  fontFamily: context.hxLook.fontBody,
  fontWeight: FontWeight.w600,
  fontSize: 11.5,
  letterSpacing: 0.1,
  height: 1.0,
  decoration: TextDecoration.none,
);
TextStyle _valueStyle(BuildContext context) => TextStyle(
  fontFamily: context.hxLook.fontDisplay,
  fontWeight: FontWeight.w700,
  fontSize: 17,
  letterSpacing: -0.3,
  height: 1.0,
  decoration: TextDecoration.none,
);

/// A sentence that doesn't fit on one line: a step smaller, with real line
/// spacing, so three lines stay readable rather than a block of headline.
TextStyle _valueWrapStyle(BuildContext context) => TextStyle(
  fontFamily: context.hxLook.fontDisplay,
  fontWeight: FontWeight.w600,
  fontSize: 15,
  letterSpacing: -0.2,
  height: 1.25,
  decoration: TextDecoration.none,
);
TextStyle _deltaBaseStyle(BuildContext context) => TextStyle(
  fontFamily: context.hxLook.fontBody,
  fontWeight: FontWeight.w700,
  fontSize: 11.5,
  height: 1.0,
  decoration: TextDecoration.none,
);
TextStyle _actionStyle(BuildContext context) => TextStyle(
  fontFamily: context.hxLook.fontBody,
  fontWeight: FontWeight.w700,
  fontSize: 12,
  letterSpacing: 0.2,
);

/// The pill's resting size. [wraps] is true when the message needed more
/// than one line, which also switches it to [_valueWrapStyle].
typedef _BannerSize = ({double width, double height, bool wraps});

double _singleLineWidth(InlineSpan span) => (TextPainter(
  text: span,
  textDirection: TextDirection.ltr,
  maxLines: 1,
)..layout()).width;

_BannerSize _measureBanner(
  BuildContext context,
  InAppNotificationItem item,
  double maxAvailable,
) {
  final labelWidth = _singleLineWidth(
    TextSpan(text: item.label, style: _labelStyle(context)),
  );
  final valueRowWidth = _singleLineWidth(
    TextSpan(
      children: [
        TextSpan(text: item.value, style: _valueStyle(context)),
        if (item.delta != null) ...[
          const TextSpan(text: '  '), // approximates the 7px gap
          TextSpan(text: item.delta, style: _deltaBaseStyle(context)),
        ],
      ],
    ),
  );
  final actionWidth = item.actionLabel == null
      ? 0.0
      : _singleLineWidth(
              TextSpan(text: item.actionLabel, style: _actionStyle(context)),
            ) +
            30.0; // 22px padding + 8px gap

  const chrome =
      _kCircleSize + _kPillPadding * 2 + _kContentGap + _kTrailingPadding;
  final natural = chrome + math.max(labelWidth, valueRowWidth) + actionWidth;
  if (natural <= maxAvailable) {
    return (
      width: natural.clamp(_kMinWidth, maxAvailable),
      height: _kPillHeight,
      wraps: false,
    );
  }

  final textWidth = maxAvailable - chrome - actionWidth;
  final wrapped = TextPainter(
    text: TextSpan(text: item.value, style: _valueWrapStyle(context)),
    textDirection: TextDirection.ltr,
    maxLines: _kMaxValueLines,
  )..layout(maxWidth: math.max(textWidth, 0));
  const labelHeight = 11.5; // _labelStyle(context) at height 1.0
  const breathing = 6.0; // a little more than the one-line pill's air
  final height =
      _kPillPadding * 2 + labelHeight + 3 + wrapped.height + breathing;
  return (
    width: maxAvailable,
    height: math.max(height, _kPillHeight),
    wraps: true,
  );
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// The flat-fill circular badge containing the achievement icon.
class _TrophyCircle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color iconColor;

  const _TrophyCircle({
    required this.icon,
    required this.color,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _kCircleSize,
      height: _kCircleSize,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: Center(child: Icon(icon, color: iconColor, size: 21)),
    );
  }
}
