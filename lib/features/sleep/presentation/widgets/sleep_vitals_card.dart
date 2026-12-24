import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/night_vitals_access_provider.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_vitals_access_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// The overnight signals the card lists, in this order.
const sleepVitalMetrics = [
  SleepMetric.sleepingHr,
  SleepMetric.lowestHr,
  SleepMetric.hrv,
  SleepMetric.respRate,
  SleepMetric.spo2,
  SleepMetric.temperature,
];

/// The vitals card with the access state behind it: it asks for the vitals
/// from a tap, and keeps offering to until they are given.
class SleepVitalsSection extends ConsumerWidget {
  const SleepVitalsSection({
    super.key,
    required this.deviations,
    this.isLastNight = true,
    this.metrics = sleepVitalMetrics,
    this.title = 'VITALS VS YOUR NORMAL',
  });

  final List<MetricDeviation> deviations;
  final bool isLastNight;
  final List<SleepMetric> metrics;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasAccess = ref.watch(nightVitalsAccessProvider).valueOrNull;
    return SleepVitalsCard(
      deviations: deviations,
      isLastNight: isLastNight,
      metrics: metrics,
      title: title,
      // Unknown (still asking the health app) is treated as given, so the
      // prompt does not flash up.
      hasAccess: hasAccess ?? true,
      onAddVitals: () async {
        if (await SleepVitalsAccessSheet.show(context)) {
          await requestNightVitals(ref);
        }
      },
    );
  }
}

/// Each overnight signal against the user's own usual: the value, a bar with
/// their usual range, and what it says. A signal still learning its normal
/// says how many nights are left.
class SleepVitalsCard extends StatelessWidget {
  const SleepVitalsCard({
    super.key,
    required this.deviations,
    required this.hasAccess,
    required this.onAddVitals,
    this.isLastNight = true,
    this.metrics = sleepVitalMetrics,
    this.title = 'VITALS VS YOUR NORMAL',
  });

  final List<MetricDeviation> deviations;
  final List<SleepMetric> metrics;
  final String title;
  final bool hasAccess;

  /// False when the page shows an older night, which is not "last night".
  final bool isLastNight;
  final VoidCallback onAddVitals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final shown = [
      for (final m in metrics)
        for (final d in deviations)
          if (d.metric == m && d.status != DeviationStatus.missing) d,
    ];

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(title),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            Text(
              hasAccess
                  ? 'No overnight vitals were recorded for this night.'
                  : 'Overnight vitals show how your body handled the night.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: hx.onSurfaceVariant,
              ),
            ),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            _VitalRow(deviation: shown[i], isLastNight: isLastNight),
          ],
          if (!hasAccess) ...[
            const SizedBox(height: 14),
            _AddVitals(onTap: onAddVitals),
          ],
        ],
      ),
    );
  }
}

class _AddVitals extends StatelessWidget {
  const _AddVitals({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return InkWell(
      onTap: onTap,
      borderRadius: HxRadius.mdAll,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: HxRadius.mdAll,
          border: Border.all(color: hx.domainRecovery.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Icon(Icons.add_circle_outline_rounded, color: hx.domainRecovery),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add overnight vitals',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'HRV, breathing, blood oxygen and wrist temperature, '
                    'against your own usual.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hx.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VitalRow extends StatelessWidget {
  const _VitalRow({required this.deviation, required this.isLastNight});

  final MetricDeviation deviation;
  final bool isLastNight;

  String get _status => switch (deviation.status) {
    DeviationStatus.normal => 'In your usual range',
    DeviationStatus.high => 'Higher than usual',
    DeviationStatus.low => 'Lower than usual',
    DeviationStatus.calibrating => _learning(deviation.nightsUntilReady),
    DeviationStatus.missing => '',
  };

  /// A signal with no earlier nights from this device is new to Herculex.
  static String _learning(int nightsLeft) =>
      nightsLeft >= SleepIntelligenceParams.minBaselineNights
      ? 'New device or first nights: learning your normal ($nightsLeft more '
            'nights)'
      : 'Learning your normal: $nightsLeft more nights';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final d = deviation;
    final off = d.isOff;
    final statusColor = off ? hx.warning : hx.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(metricLabel(d.metric), style: theme.textTheme.bodyMedium),
            Text(
              metricValueText(d),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        if (d.usualRange != null) ...[
          const SizedBox(height: 6),
          SleepRangeBar(
            value: metricShownValue(d.metric, d.value!),
            low: metricShownValue(d.metric, d.usualRange!.low),
            high: metricShownValue(d.metric, d.usualRange!.high),
            dotColor: off ? hx.warning : null,
          ),
          const SizedBox(height: 4),
          Text(
            '${isLastNight ? 'Last night' : 'This night'} · '
            'your usual ${metricRangeText(d)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: hx.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
        ],
        Text(
          _status,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.hxTextOn(statusColor),
            fontSize: 11,
            fontWeight: off ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}

/// A track with the user's usual range lit and a dot for the night's value.
///
/// The dot slides in from the start of the track. A value outside the usual
/// range overshoots its place and settles back, while the dot turns [dotColor]:
/// the movement says "this one is off". A new value slides from where the dot
/// was. With Reduce Motion on, the dot is simply there.
class SleepRangeBar extends StatefulWidget {
  const SleepRangeBar({
    super.key,
    required this.value,
    required this.low,
    required this.high,
    this.dotColor,
  });

  /// The night's value, and the usual range it is drawn against.
  final double value;
  final double low;
  final double high;

  /// Defaults to the recovery colour; a value worth a look passes its own.
  final Color? dotColor;

  /// How long the dot takes to settle.
  static const slideDuration = Duration(milliseconds: 700);

  @override
  State<SleepRangeBar> createState() => _SleepRangeBarState();
}

class _SleepRangeBarState extends State<SleepRangeBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: SleepRangeBar.slideDuration,
  );

  /// Where the dot starts, as a share of the track.
  double _from = 0;
  bool _started = false;

  /// The scale reaches a little past the usual range, and further when the
  /// night's value sits outside it.
  static double _share(SleepRangeBar bar, double v) {
    final pad = (bar.high - bar.low) * 0.5;
    final min = (bar.value < bar.low ? bar.value : bar.low) - pad;
    final max = (bar.value > bar.high ? bar.value : bar.high) + pad;
    return ((v - min) / (max - min)).clamp(0.0, 1.0);
  }

  static bool _outside(SleepRangeBar bar) =>
      bar.value < bar.low || bar.value > bar.high;

  /// How far along the way the dot is, 0 at its start and 1 in place; past 1
  /// while it overshoots.
  double _progress(SleepRangeBar bar) =>
      (_outside(bar) ? Curves.easeOutBack : HxMotion.emphasized).transform(
        _controller.value,
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (HxMotion.isReduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(SleepRangeBar old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value &&
        old.low == widget.low &&
        old.high == widget.high) {
      return;
    }
    // From wherever the dot was drawn, to the new value.
    final was = _share(old, old.value);
    _from = _from + (was - _from) * _progress(old);
    if (HxMotion.isReduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final bar = widget;
    final low = _share(bar, bar.low);
    final high = _share(bar, bar.high);
    final place = _share(bar, bar.value);
    final dot = BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: hx.onSurface, width: 1.5),
    );
    final end = bar.dotColor;

    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          return Stack(
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color:
                      context.hxTrack ??
                      hx.outlineVariant.withValues(alpha: 0.35),
                  borderRadius: HxRadius.pillAll,
                ),
              ),
              Positioned(
                left: low * width,
                width: (high - low) * width,
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: hx.domainRecovery.withValues(alpha: 0.5),
                    borderRadius: HxRadius.pillAll,
                  ),
                ),
              ),
              Positioned(
                left: place * width - 6,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = _controller.value;
                    final at = _from + (place - _from) * _progress(bar);
                    return Transform.translate(
                      offset: Offset((at - place) * width, 0),
                      child: Stack(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: dot.copyWith(color: hx.domainRecovery),
                          ),
                          if (end != null)
                            Opacity(
                              opacity: const Interval(0.55, 1).transform(t),
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: dot.copyWith(color: end),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
