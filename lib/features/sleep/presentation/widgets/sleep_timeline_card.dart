import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/night_heart_series.dart';
import 'package:herculex/features/sleep/domain/night_notes.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/night_scrub.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// The lanes of the hypnogram, top to bottom.
const sleepTimelineLanes = [
  SleepStage.awake,
  SleepStage.rem,
  SleepStage.light,
  SleepStage.deep,
];

const _laneHeight = 26.0;
const _labelWidth = 44.0;

/// The night hour by hour, one lane per stage, with the numbered notes under
/// it. Drag a finger along the night and a playhead names the moment under it,
/// and [onFocus] lets the ring light the same moment.
class SleepTimelineCard extends ConsumerStatefulWidget {
  const SleepTimelineCard({
    super.key,
    required this.night,
    required this.use24h,
    this.asleepPercent,
    this.onFocus,
  });

  final StagedNight night;
  final bool use24h;

  /// Share of the time in bed spent asleep, when known.
  final int? asleepPercent;

  /// Called with the moment under the finger, and with null when it lifts.
  final ValueChanged<DateTime?>? onFocus;

  @override
  ConsumerState<SleepTimelineCard> createState() => _SleepTimelineCardState();
}

class _SleepTimelineCardState extends ConsumerState<SleepTimelineCard> {
  final _at = ValueNotifier<DateTime?>(null);

  /// Set at the first touch. The night's heart rate is read from the health
  /// store only then, not when the page opens.
  bool _touched = false;

  /// The stretch the playhead last sat in; a change is a snap.
  SleepSegment? _segment;

  StagedNight get night => widget.night;
  bool get use24h => widget.use24h;
  int? get asleepPercent => widget.asleepPercent;

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  void _scrub(double dx, double width) {
    if (!_touched) setState(() => _touched = true);
    final at = nightTimeAt(night, (dx - _labelWidth) / (width - _labelWidth));
    final segment = segmentAt(night, at);
    if (segment != _segment) {
      _segment = segment;
      Haptics.selection();
    }
    _at.value = at;
    widget.onFocus?.call(at);
  }

  /// The finger lifted.
  void _release() {
    _segment = null;
    _clear();
  }

  /// Takes the playhead away. A tap that turns into a drag cancels first and
  /// scrubs straight after, so the stretch it was in is kept: the drag does
  /// not snap a second time.
  void _clear() {
    _at.value = null;
    widget.onFocus?.call(null);
  }

  /// "03:10 · Deep · HR 48", for the moment under the finger. The heart rate
  /// is left out until the store has answered, or when it has no reading near.
  String _readout(DateTime at, NightHeartSeries? heart) {
    final stage = segmentAt(night, at)?.stage;
    final bpm = heart?.bpmAt(at);
    return '${clockText(at, use24h: use24h)} · '
        '${stage == null ? 'No data' : sleepStageName(stage)}'
        '${bpm == null ? '' : ' · HR $bpm'}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final notes = nightNotes(night.segments);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );
    final length = night.to.difference(night.from);
    final heart = _touched
        ? ref
              .watch(nightHeartRateProvider((from: night.from, to: night.to)))
              .asData
              ?.value
        : null;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(
            'YOUR NIGHT, HOUR BY HOUR',
            trailing: ValueListenableBuilder<DateTime?>(
              valueListenable: _at,
              builder: (context, at, _) => at != null
                  ? Text(
                      _readout(at, heart),
                      style: muted?.copyWith(
                        color: hx.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : Text(
                      asleepPercent == null
                          ? '${formatSleepMinutes(length.inMinutes)} in bed'
                          : '${formatSleepMinutes(length.inMinutes)} in bed · '
                                '$asleepPercent% asleep',
                      style: muted,
                    ),
            ),
          ),
          const SizedBox(height: 14),
          HxPlate(
            child: Column(
              children: [
                SizedBox(
                  height: _laneHeight * sleepTimelineLanes.length + 14,
                  width: double.infinity,
                  child: LayoutBuilder(
                    builder: (context, box) => GestureDetector(
                      key: const ValueKey('sleep-timeline-scrub'),
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (d) =>
                          _scrub(d.localPosition.dx, box.maxWidth),
                      onHorizontalDragUpdate: (d) =>
                          _scrub(d.localPosition.dx, box.maxWidth),
                      onHorizontalDragEnd: (_) => _release(),
                      onHorizontalDragCancel: _release,
                      onTapDown: (d) =>
                          _scrub(d.localPosition.dx, box.maxWidth),
                      onTapUp: (_) => _release(),
                      onTapCancel: _clear,
                      child: CustomPaint(
                        painter: _TimelinePainter(
                          night: night,
                          notes: notes,
                          grid: hx.outlineVariant.withValues(alpha: 0.35),
                          marker: hx.onSurface,
                          markerText: hx.background,
                          labelStyle: muted ?? const TextStyle(fontSize: 11),
                          playhead: _at,
                          stages: HxSleepStages.of(context),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: _labelWidth, top: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(clockText(night.from, use24h: use24h), style: muted),
                      Text(
                        clockText(night.from.add(length ~/ 2), use24h: use24h),
                        style: muted,
                      ),
                      Text(clockText(night.to, use24h: use24h), style: muted),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < notes.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hx.onSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: hx.background,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      notes[i].text,
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter({
    required this.night,
    required this.notes,
    required this.grid,
    required this.marker,
    required this.markerText,
    required this.labelStyle,
    required this.playhead,
    required this.stages,
  }) : super(repaint: playhead);

  final StagedNight night;
  final List<NightNote> notes;
  final Color grid;
  final Color marker;
  final Color markerText;
  final TextStyle labelStyle;

  /// The moment being dragged over, if any.
  final ValueListenable<DateTime?> playhead;

  final HxSleepStages stages;

  @override
  void paint(Canvas canvas, Size size) {
    final length = night.to.difference(night.from).inSeconds;
    if (length <= 0) return;
    const top = 14.0;
    final width = size.width - _labelWidth;
    double x(DateTime t) =>
        _labelWidth +
        width * (t.difference(night.from).inSeconds / length).clamp(0.0, 1.0);
    double laneTop(SleepStage stage) =>
        top + _laneHeight * sleepTimelineLanes.indexOf(stage);

    for (final stage in sleepTimelineLanes) {
      final y = laneTop(stage);
      canvas.drawLine(
        Offset(_labelWidth, y + _laneHeight - 1),
        Offset(size.width, y + _laneHeight - 1),
        Paint()..color = grid,
      );
      _text(
        canvas,
        sleepStageName(stage),
        labelStyle,
        Offset(0, y + _laneHeight / 2),
      );
    }

    for (final s in night.segments) {
      final y = laneTop(s.stage) + 5;
      final left = x(s.from);
      // A very short wake-up still has to be seen.
      final right = x(s.to) < left + 2 ? left + 2 : x(s.to);
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          y,
          right,
          y + _laneHeight - 10,
          const Radius.circular(3),
        ),
        Paint()..color = sleepStageColor(s.stage, stages),
      );
    }

    for (var i = 0; i < notes.length; i++) {
      final centre = Offset(
        x(notes[i].at).clamp(_labelWidth + 8, size.width - 8),
        7,
      );
      canvas.drawCircle(centre, 7, Paint()..color = marker);
      _text(
        canvas,
        '${i + 1}',
        labelStyle.copyWith(
          color: markerText,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
        centre,
        centred: true,
      );
    }

    if (playhead.value case final at?) {
      final px = x(at);
      canvas.drawLine(
        Offset(px, top),
        Offset(px, size.height),
        Paint()
          ..color = marker
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(Offset(px, top), 4, Paint()..color = marker);
    }
  }

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset at, {
    bool centred = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      at - Offset(centred ? painter.width / 2 : 0, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(_TimelinePainter old) =>
      old.night != night ||
      old.grid != grid ||
      old.marker != marker ||
      old.stages != stages;
}
