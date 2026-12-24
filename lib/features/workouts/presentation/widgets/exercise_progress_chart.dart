import 'package:flutter/material.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/domain/exercise_progress.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_detail_chrome.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_progress_format.dart';
import 'package:intl/intl.dart' show DateFormat;

enum ProgressRange {
  month('1M', 30, 'in 1 month'),
  quarter('3M', 91, 'in 3 months'),
  year('1Y', 365, 'in 1 year'),
  all('All', null, 'overall');

  const ProgressRange(this.label, this.days, this.spoken);
  final String label;
  final int? days;
  final String spoken;

  DateTime? since(DateTime now) => days == null ? null : now.addDays(-days!);
}

/// The trend card: best set or session total over time, records marked.
class ExerciseProgressChartCard extends StatefulWidget {
  const ExerciseProgressChartCard({
    super.key,
    required this.progress,
    required this.format,
    required this.now,
  });

  final ExerciseProgress progress;
  final ExerciseProgressFormat format;
  final DateTime now;

  @override
  State<ExerciseProgressChartCard> createState() =>
      _ExerciseProgressChartCardState();
}

class _ExerciseProgressChartCardState extends State<ExerciseProgressChartCard> {
  bool _totals = false;
  ProgressRange _range = ProgressRange.quarter;

  /// The point being touched; the latest one when null.
  int? _selected;

  ({String title, String chip}) _names(bool totals) {
    if (totals) {
      return widget.progress.isLoadScored
          ? (title: 'Session volume', chip: 'Volume')
          : (title: 'Session total', chip: 'Total');
    }
    return switch (widget.progress.measure) {
      ExerciseMeasure.e1rm => (title: 'Estimated 1RM', chip: 'e1RM'),
      ExerciseMeasure.reps => (title: 'Most reps in a set', chip: 'Best set'),
      ExerciseMeasure.duration => (title: 'Longest set', chip: 'Best set'),
      ExerciseMeasure.distance => (title: 'Farthest set', chip: 'Best set'),
      ExerciseMeasure.calories => (title: 'Best set', chip: 'Best set'),
    };
  }

  String _text(double value) =>
      _totals ? widget.format.total(value) : widget.format.measuredText(value);

  /// `▲ 6.3% in 3 months`.
  (String, int)? _delta(List<ProgressPoint> points) {
    if (points.length < 2) return null;
    final first = points.first.value;
    final change = (points.last.value - first) / first * 100;
    if (change.abs() < 0.05) return ('No change ${_range.spoken}', 0);
    final arrow = change > 0 ? '▲' : '▼';
    return (
      '$arrow ${change.abs().toStringAsFixed(1)}% ${_range.spoken}',
      change > 0 ? 1 : -1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final points = widget.progress.series(
      since: _range.since(widget.now),
      totals: _totals,
    );
    final delta = _delta(points);
    final title = _names(_totals).title;
    final selected = points.isEmpty
        ? null
        : (_selected ?? points.length - 1).clamp(0, points.length - 1);

    return ExercisePanel(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExercisePanelTitle(title),
                    if (delta != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        delta.$1,
                        style: exerciseTextStyle(
                          context,
                          13,
                          color: delta.$2 > 0
                              ? hx.success
                              : delta.$2 < 0
                              ? context.hxWarningText
                              : hx.secondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _ModeSwitch(
                labels: (_names(false).chip, _names(true).chip),
                totals: _totals,
                onChanged: (totals) => setState(() {
                  _totals = totals;
                  _selected = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (points.isEmpty)
            SizedBox(
              height: 170,
              child: Center(
                child: Text(
                  'Nothing logged ${_range == ProgressRange.all ? 'yet' : _range.spoken}.',
                  style: exerciseTextStyle(context, 13, color: hx.secondary),
                ),
              ),
            )
          else
            _Plot(
              points: points,
              selected: selected!,
              tag: _text(points[selected].value),
              semanticLabel:
                  '$title from ${_text(points.first.value)} to '
                  '${_text(points.last.value)}',
              axisLabel: (value) => _totals
                  ? widget.format.total(value)
                  : widget.format.measured(value).value,
              onSelect: (index) {
                if (index == _selected) return;
                setState(() => _selected = index);
              },
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final range in ProgressRange.values)
                _RangeButton(
                  label: range.label,
                  selected: range == _range,
                  onTap: () => setState(() {
                    _range = range;
                    _selected = null;
                  }),
                ),
              const Spacer(),
              if (points.any((p) => p.isRecord)) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: hx.macroFat,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'PR',
                  style: exerciseTextStyle(context, 12, color: hx.secondary),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.labels,
    required this.totals,
    required this.onChanged,
  });

  final (String, String) labels;
  final bool totals;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    Widget segment(String label, bool value) => Semantics(
      button: true,
      selected: totals == value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (totals == value) return;
          Haptics.selection();
          onChanged(value);
        },
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: totals == value
                ? hx.primary
                : hx.primary.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Text(
            label,
            style: exerciseTextStyle(
              context,
              13,
              weight: FontWeight.w800,
              color: totals == value ? hx.onPrimary : hx.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: hx.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [segment(labels.$1, false), segment(labels.$2, true)],
      ),
    );
  }
}

class _RangeButton extends StatelessWidget {
  const _RangeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.selection();
          onTap();
        },
        child: Container(
          height: 36,
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          margin: const EdgeInsets.only(right: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? hx.surfaceVariant
                : hx.surfaceVariant.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: exerciseTextStyle(
              context,
              13,
              weight: selected ? FontWeight.w800 : FontWeight.w700,
              color: selected ? hx.onSurface : hx.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _Plot extends StatelessWidget {
  const _Plot({
    required this.points,
    required this.selected,
    required this.tag,
    required this.semanticLabel,
    required this.axisLabel,
    required this.onSelect,
  });

  final List<ProgressPoint> points;
  final int selected;
  final String tag;
  final String semanticLabel;
  final String Function(double) axisLabel;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      label: semanticLabel,
      image: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, 170);
          final painter = _ProgressPainter(
            points: points,
            selected: selected,
            tag: tag,
            axisLabel: axisLabel,
            line: hx.primaryText,
            fill: hx.primary,
            onFill: hx.onPrimary,
            grid: hx.outlineVariant,
            muted: hx.secondary,
            record: hx.macroFat,
            ring: hx.surfaceContainer,
            textScaler: MediaQuery.textScalerOf(context),
            fontFamily: context.hxLook.fontBody,
          );
          void select(Offset position) =>
              onSelect(painter.nearestIndex(position.dx, size));
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => select(details.localPosition),
            // Horizontal only, so the page still scrolls under the chart.
            onHorizontalDragUpdate: (details) => select(details.localPosition),
            child: CustomPaint(size: size, painter: painter),
          );
        },
      ),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter({
    required this.points,
    required this.selected,
    required this.tag,
    required this.axisLabel,
    required this.line,
    required this.fill,
    required this.onFill,
    required this.grid,
    required this.muted,
    required this.record,
    required this.ring,
    required this.textScaler,
    required this.fontFamily,
  });

  final List<ProgressPoint> points;
  final int selected;
  final String tag;
  final String Function(double) axisLabel;
  final Color line, fill, onFill, grid, muted, record, ring;
  final TextScaler textScaler;
  final String fontFamily;

  static const _top = 32.0;
  static const _bottom = 24.0;
  static const _inset = 8.0;

  TextPainter _label(String text, Color color, {double size = 11}) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: fontFamily,
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();

  (double, double) get _bounds {
    var low = points.first.value;
    var high = low;
    for (final point in points) {
      if (point.value < low) low = point.value;
      if (point.value > high) high = point.value;
    }
    // A flat line still needs room around it.
    final padding = high - low < 1e-6 ? (high.abs() * 0.05) + 1 : 0.0;
    return (low - padding, high + padding);
  }

  double get _axisWidth {
    final (low, high) = _bounds;
    var width = 0.0;
    for (final value in [low, (low + high) / 2, high]) {
      final painter = _label(axisLabel(value), muted);
      if (painter.width > width) width = painter.width;
    }
    return width + 8;
  }

  double _x(int index, double left, double right) {
    final first = points.first.date.millisecondsSinceEpoch;
    final span = points.last.date.millisecondsSinceEpoch - first;
    if (span <= 0) return right;
    final elapsed = points[index].date.millisecondsSinceEpoch - first;
    return left + (right - left) * elapsed / span;
  }

  int nearestIndex(double dx, Size size) {
    final left = _axisWidth;
    final right = size.width - _inset;
    var nearest = 0;
    var distance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final d = (_x(i, left, right) - dx).abs();
      if (d < distance) {
        distance = d;
        nearest = i;
      }
    }
    return nearest;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (low, high) = _bounds;
    final left = _axisWidth;
    final right = size.width - _inset;
    final bottom = size.height - _bottom;
    double y(double value) =>
        bottom - (bottom - _top) * (value - low) / (high - low);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final value in [low, (low + high) / 2, high]) {
      canvas.drawLine(
        Offset(left, y(value)),
        Offset(size.width, y(value)),
        gridPaint,
      );
      final label = _label(axisLabel(value), muted);
      label.paint(canvas, Offset(0, y(value) - label.height / 2));
    }

    final offsets = [
      for (var i = 0; i < points.length; i++)
        Offset(_x(i, left, right), y(points[i].value)),
    ];
    if (offsets.length > 1) {
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (final offset in offsets.skip(1)) {
        path.lineTo(offset.dx, offset.dy);
      }
      final area = Path.from(path)
        ..lineTo(offsets.last.dx, bottom + 6)
        ..lineTo(offsets.first.dx, bottom + 6)
        ..close();
      canvas
        ..drawPath(area, Paint()..color = fill.withValues(alpha: 0.12))
        ..drawPath(
          path,
          Paint()
            ..color = line
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
    }

    for (var i = 0; i < offsets.length; i++) {
      if (points[i].isRecord && i != selected) {
        canvas.drawCircle(offsets[i], 4, Paint()..color = record);
      }
    }

    final dot = offsets[selected];
    canvas
      ..drawCircle(dot, 7.5, Paint()..color = ring)
      ..drawCircle(dot, 5.5, Paint()..color = line);

    final tagText = _label(tag, onFill, size: 12);
    final tagWidth = tagText.width + 18;
    final tagLeft = (dot.dx - tagWidth / 2).clamp(0.0, size.width - tagWidth);
    final tagTop = (dot.dy - tagText.height - 20).clamp(0.0, bottom);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(tagLeft, tagTop, tagWidth, tagText.height + 8),
        const Radius.circular(8),
      ),
      Paint()..color = fill,
    );
    tagText.paint(canvas, Offset(tagLeft + 9, tagTop + 4));

    _paintDates(canvas, size, left, right);
  }

  /// First, middle and last date, dropping any that would repeat.
  void _paintDates(Canvas canvas, Size size, double left, double right) {
    final first = points.first.date;
    final last = points.last.date;
    final days = last.difference(first).inDays;
    final format = DateFormat(
      days > 365
          ? 'MMM yy'
          : days > 75
          ? 'MMM'
          : 'MMM d',
    );
    final middle = first.addDays(days ~/ 2);
    final labels = <String>{};
    for (final (date, anchor) in [(first, 0.0), (middle, 0.5), (last, 1.0)]) {
      final text = format.format(date);
      if (!labels.add(text)) continue;
      final label = _label(text, muted);
      final position = left + (right - left - label.width) * anchor;
      label.paint(canvas, Offset(position, size.height - label.height));
    }
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.tag != tag ||
      old.line != line ||
      old.ring != ring ||
      old.fontFamily != fontFamily;
}
