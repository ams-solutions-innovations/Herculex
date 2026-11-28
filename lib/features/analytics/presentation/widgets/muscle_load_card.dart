import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/muscle_load_map.dart';
import 'package:herculex/features/analytics/presentation/widgets/body_map_geometry.dart';
import 'package:herculex/features/analytics/presentation/widgets/muscle_body_map.dart';

/// Insights card: front and back body figures with the most-loaded muscles
/// lit up.
///
/// Built on [recoveryV3Provider], the same numbers as the Muscle Recovery
/// card, so the two never disagree.
class MuscleLoadCard extends ConsumerStatefulWidget {
  const MuscleLoadCard({super.key});

  @override
  ConsumerState<MuscleLoadCard> createState() => _MuscleLoadCardState();
}

class _MuscleLoadCardState extends ConsumerState<MuscleLoadCard> {
  var _metric = MuscleMapMetric.load;
  String? _selected;

  void _toggle(String muscle) =>
      setState(() => _selected = _selected == muscle ? null : muscle);

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final recovery = ref.watch(recoveryV3Provider);

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Muscle map',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: HxSpace.x1),
          Text(
            _metric == MuscleMapMetric.load
                ? 'Working sets per muscle over the last 7 days.'
                : 'How far each muscle is from recovered, right now.',
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          ),
          const SizedBox(height: HxSpace.x4),
          HxTopTabs(
            labels: const ['Last 7 days', 'Fatigue now'],
            index: _metric.index,
            onChanged: (i) =>
                setState(() => _metric = MuscleMapMetric.values[i]),
          ),
          const SizedBox(height: HxSpace.x5),
          recovery.when(
            skipLoadingOnReload: true,
            loading: () => const SizedBox(
              height: 260,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: HxSpace.x6),
              child: Text(
                'Could not load your muscle data.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hx.secondary,
                ),
              ),
            ),
            data: (list) =>
                _content(context, MuscleLoadMap.compute(list, _metric)),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Map<String, MuscleLoad> loads) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final ranked = MuscleLoadMap.ranked(loads);
    final selected = _selected == null ? null : loads[_selected];
    final rows = selected != null ? [selected] : ranked.take(3).toList();
    final isLoad = _metric == MuscleMapMetric.load;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              children: [
                MuscleBodyMap(
                  loads: loads,
                  selected: _selected,
                  onMuscleTap: _toggle,
                  semanticLabel: ranked.isEmpty
                      ? 'Body map. No muscles trained recently.'
                      : 'Body map. ${isLoad ? 'Most loaded' : 'Most fatigued'}: '
                            '${ranked.take(3).map((m) => m.muscle).join(', ')}.',
                ),
                const SizedBox(height: HxSpace.x2),
                const _SideLabels(),
              ],
            ),
          ),
        ),
        const SizedBox(height: HxSpace.x4),
        _Legend(metric: _metric),
        const SizedBox(height: HxSpace.x4),
        if (rows.isEmpty)
          Text(
            isLoad
                ? 'No working sets in the last 7 days yet. Log a workout and '
                      'the map lights up.'
                : 'Every muscle is recovered.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  selected != null
                      ? 'SELECTED'
                      : (isLoad ? 'MOST LOADED' : 'MOST FATIGUED'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.secondary,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (selected != null)
                TextButton(
                  onPressed: () => setState(() => _selected = null),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
                    minimumSize: const Size(0, 32),
                  ),
                  child: const Text('Show top'),
                ),
            ],
          ),
          const SizedBox(height: HxSpace.x1),
          for (final load in rows)
            _MuscleRow(
              load: load,
              metric: _metric,
              onTap: () =>
                  context.push(AppPaths.muscleVolumeDetail(load.muscle)),
            ),
        ],
      ],
    );
  }
}

/// FRONT / BACK under the figures, centred on each one.
class _SideLabels extends StatelessWidget {
  const _SideLabels();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: context.hx.secondary,
      letterSpacing: 1.2,
      fontWeight: FontWeight.w700,
    );
    final figure = BodyMapGeometry.figureWidth.round();
    return Row(
      children: [
        Expanded(
          flex: figure,
          child: Text('FRONT', textAlign: TextAlign.center, style: style),
        ),
        Spacer(flex: MuscleBodyMap.gap.round()),
        Expanded(
          flex: figure,
          child: Text('BACK', textAlign: TextAlign.center, style: style),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.metric});

  final MuscleMapMetric metric;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: hx.secondary);
    final isLoad = metric == MuscleMapMetric.load;
    return Row(
      children: [
        Text(isLoad ? 'None' : 'Recovered', style: style),
        const SizedBox(width: HxSpace.x2),
        Expanded(
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              borderRadius: HxRadius.pillAll,
              gradient: LinearGradient(
                stops: const [0, MuscleLoadMap.minVisibleIntensity, 0.5, 1],
                colors: [
                  MuscleBodyMap.restColor(hx),
                  MuscleBodyMap.fillFor(hx, MuscleLoadMap.minVisibleIntensity),
                  MuscleBodyMap.fillFor(hx, 0.5),
                  MuscleBodyMap.fillFor(hx, 1),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: HxSpace.x2),
        Text(
          isLoad ? '${MuscleLoadMap.fullLoadSets.round()}+ sets' : 'Fatigued',
          style: style,
        ),
      ],
    );
  }
}

class _MuscleRow extends StatelessWidget {
  const _MuscleRow({
    required this.load,
    required this.metric,
    required this.onTap,
  });

  final MuscleLoad load;
  final MuscleMapMetric metric;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(HxRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: HxSpace.x1,
          vertical: HxSpace.x2,
        ),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: MuscleBodyMap.fillFor(hx, load.intensity),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: HxSpace.x3),
            Expanded(
              child: Text(
                load.muscle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              MuscleLoadMap.describe(load, metric),
              style: theme.textTheme.bodyMedium?.copyWith(color: hx.secondary),
            ),
            const SizedBox(width: HxSpace.x1),
            Icon(Icons.chevron_right_rounded, size: 18, color: hx.secondary),
          ],
        ),
      ),
    );
  }
}
