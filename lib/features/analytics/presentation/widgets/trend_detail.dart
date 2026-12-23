import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trend_text.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/widgets/trend_chart.dart';

/// One measure at a time: its chart, where it is heading and what that means.
class TrendDetail extends ConsumerStatefulWidget {
  const TrendDetail({super.key, this.initialKey});

  /// The measure to open on, from the row that was tapped.
  final String? initialKey;

  @override
  ConsumerState<TrendDetail> createState() => _TrendDetailState();
}

class _TrendDetailState extends ConsumerState<TrendDetail> {
  late String? _key = widget.initialKey;
  TrendRange _range = TrendRange.weeks4;

  @override
  Widget build(BuildContext context) {
    final inputs = ref.watch(dailyBriefInputsProvider);
    return inputs.when(
      skipLoadingOnReload: true,
      loading: () => const SizedBox(
        height: 160,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) =>
          HxLoadError(error, message: "Couldn't load your trends."),
      data: (data) {
        final now = ref.watch(clockProvider).now();
        final sources = [
          for (final s in trendSources(data))
            if (readTrend(s, TrendRange.year, now) != null) s,
        ];
        if (sources.isEmpty) return const _NoTrends();
        final source = sources.firstWhere(
          (s) => s.key == _key,
          orElse: () => sources.first,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in sources)
                    Padding(
                      padding: const EdgeInsets.only(right: HxSpace.x2),
                      child: HxPill(
                        selected: s.key == source.key,
                        onTap: () => setState(() => _key = s.key),
                        child: Text(s.label),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: HxSpace.x5),
            ..._read(context, source, readTrend(source, _range, now)),
          ],
        );
      },
    );
  }

  List<Widget> _read(
    BuildContext context,
    TrendSource source,
    TrendRead? read,
  ) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final color = read == null ? hx.secondary : trendColor(hx, read.status);
    final muted = theme.textTheme.bodySmall?.copyWith(color: hx.secondary);

    final ranges = Wrap(
      spacing: HxSpace.x2,
      children: [
        for (final r in TrendRange.values)
          HxPill(
            selected: r == _range,
            onTap: () => setState(() => _range = r),
            child: Text(r.label),
          ),
      ],
    );

    final note = read != null && context.hxLook.insightNotes
        ? trendNote(read, ref.watch(clockProvider).now())
        : null;
    final sure = note == null || note.confidence == Confidence.hidden
        ? null
        : note.howSure;

    return [
      Text(trendTitle(source), style: muted),
      if (read == null) ...[
        const SizedBox(height: HxSpace.x3),
        ranges,
        const SizedBox(height: HxSpace.x4),
        Text(
          'Not enough logged in this range yet. Try a longer one.',
          style: theme.textTheme.bodyMedium,
        ),
      ] else ...[
        const SizedBox(height: HxSpace.x1),
        Wrap(
          spacing: HxSpace.x3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              source.format(read.latest),
              style: theme.textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              read.word,
              style: theme.textTheme.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: HxSpace.x1),
        Text(trendSubline(read), style: theme.textTheme.bodyMedium),
        const SizedBox(height: HxSpace.x4),
        ranges,
        const SizedBox(height: HxSpace.x3),
        TrendChart(trend: read),
        const SizedBox(height: HxSpace.x2),
        Text(
          [
            'Solid: you',
            if (read.forecast != null) 'dashed: if you keep this up',
            if (source.goal != null) 'dotted: your goal',
          ].join(' · '),
          style: muted,
        ),
        const SizedBox(height: HxSpace.x4),
        Row(
          children: [
            _Stat('CHANGE', source.formatChange(read.change), color: color),
            const SizedBox(width: HxSpace.x2),
            _Stat('PER WEEK', source.formatPace(read.perWeek)),
            const SizedBox(width: HxSpace.x2),
            _Stat('GOAL BY', goalByLabel(read)),
          ],
        ),
        const SizedBox(height: HxSpace.x4),
        HxCard(
          accent: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'WHAT THIS MEANS',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: HxSpace.x2),
              Text(trendMeaning(read), style: theme.textTheme.bodyMedium),
              if (sure != null) ...[
                const SizedBox(height: HxSpace.x2),
                Text(sure, style: muted),
              ],
            ],
          ),
        ),
      ],
    ];
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: HxCard(
        padding: const EdgeInsets.all(HxSpace.x3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: context.hx.secondary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: HxSpace.x2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoTrends extends StatelessWidget {
  const _NoTrends();

  @override
  Widget build(BuildContext context) => HxCard(
    child: Text(
      'No trends yet. Two weeks of weight, sleep, food or one lift is enough '
      'for the first one.',
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
}
