part of '../insights_trends_view.dart';

class _ThisWeekHero extends ConsumerWidget {
  const _ThisWeekHero({this.isDesktop = false});

  final bool isDesktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final summary = ref.watch(insightsWeekSummaryProvider);
    final weight = ref.watch(weightFormatProvider);

    return HxCard(
      accent: hx.domainTraining,
      padding: EdgeInsets.all(isDesktop ? HxSpace.x6 : HxSpace.x5),
      child: summary.when(
        loading: () => SizedBox(
          height: isDesktop ? 160 : 120,
          child: const Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => const Text('Could not load this week.'),
        data: (s) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isDesktop)
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: hx.domainTraining.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: hx.domainTraining.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 14,
                          color: hx.domainTraining,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'THIS WEEK',
                          style: theme.textTheme.labelSmall?.copyWith(
                            // The chip sits on a washed card, so at night
                            // the orange needs lifting.
                            color: context.hxInk(
                              context.hxTextOn(hx.domainTraining),
                              tint: 0.15,
                              on: Color.alphaBlend(
                                hx.domainTraining.withValues(
                                  alpha: hx.isDark ? 0.16 : 0.12,
                                ),
                                hx.surfaceContainerLowest,
                              ),
                            ),
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Live Pulse',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: hx.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              )
            else
              Text(
                'THIS WEEK',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: hx.secondary,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            SizedBox(height: isDesktop ? 16 : 12),
            Row(
              children: [
                Expanded(
                  child: _HeroNumber(
                    value: '${s.sessions}',
                    label: s.sessions == 1 ? 'workout' : 'workouts',
                    isDesktop: isDesktop,
                  ),
                ),
                Expanded(
                  child: _HeroNumber(
                    value: weight.format(s.tonnageKg),
                    label: _changeLabel(s),
                    isDesktop: isDesktop,
                  ),
                ),
                Expanded(
                  child: _HeroNumber(
                    value: '${(s.readiness * 100).round()}%',
                    label: 'ready',
                    color: _readinessColor(hx, s.readiness),
                    isDesktop: isDesktop,
                  ),
                ),
              ],
            ),
            SizedBox(height: isDesktop ? 18 : 14),
            if (isDesktop)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: hx.surfaceContainerLowest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hx.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 18,
                      color: hx.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s.advice,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: hx.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(s.advice, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static String _changeLabel(InsightsWeekSummary s) {
    final change = s.tonnageChange;
    if (change == null) {
      return 'volume';
    }
    final pct = (change * 100).round();
    return pct >= 0 ? '+$pct% vs last wk' : '$pct% vs last wk';
  }

  static Color _readinessColor(HxColors hx, double readiness) {
    if (readiness >= 0.6) {
      return hx.success;
    }
    if (readiness >= 0.3) {
      return hx.warning;
    }
    return hx.danger;
  }
}

class _HeroNumber extends StatelessWidget {
  const _HeroNumber({
    required this.value,
    required this.label,
    this.color,
    this.isDesktop = false,
  });

  final String value;
  final String label;
  final Color? color;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style:
                (isDesktop
                        ? theme.textTheme.headlineMedium
                        : theme.textTheme.headlineSmall)
                    ?.copyWith(fontWeight: FontWeight.w800, color: color),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: context.hx.secondary,
            fontWeight: isDesktop ? FontWeight.w600 : null,
          ),
        ),
      ],
    );
  }
}
