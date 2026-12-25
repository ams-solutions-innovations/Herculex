import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/data/analytics_repository.dart';
import 'package:herculex/features/analytics/domain/insights_week_summary.dart';
import 'package:herculex/features/analytics/presentation/widgets/cns_recovery_cards.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_floor.dart';
import 'package:herculex/features/analytics/presentation/widgets/muscle_load_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/trend_detail.dart';
import 'package:herculex/features/labs/presentation/labs_view.dart';
import 'package:herculex/features/weekly_report/presentation/widgets/weekly_reports_entry_card.dart';
import 'package:intl/intl.dart';

part 'insights_trends_view/_correlation_cards.part.dart';
part 'insights_trends_view/_training_cards.part.dart';
part 'insights_trends_view/_week_hero.part.dart';

/// "See the numbers": one trend in detail, then every chart the app has,
/// grouped. Wide windows lay each group out in two columns.
class InsightsTrendsView extends ConsumerWidget {
  const InsightsTrendsView({super.key, this.trendKey});

  /// The measure to open on.
  final String? trendKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final isDesktop = MediaQuery.sizeOf(context).width >= HxBreakpoints.rail;

    return HxScreenShell(
      title: 'Trends',
      maxContentWidth: isDesktop
          ? HxBreakpoints.wideMax
          : HxBreakpoints.readingMax,
      children: [
        TrendDetail(initialKey: trendKey),
        const SizedBox(height: HxSpace.x8),
        Text(
          'All the numbers',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          'Every chart the app has today, grouped. Nothing removed.',
          style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
        ),
        _Group(
          'TRAINING',
          color: hx.domainTraining,
          twoColumns: isDesktop,
          children: [
            _ThisWeekHero(isDesktop: isDesktop),
            const WeeklyReportsEntryCard(),
            const MuscleLoadCard(),
            const RecoveryDetailCard(),
            const CnsTrendCard(),
            const _OneRmCard(),
            const _TonnageCard(),
            const _BalanceCard(),
          ],
        ),
        _Group(
          'SLEEP',
          color: hx.domainRecovery,
          children: [
            _LinkRow(
              'Sleep',
              'Last night, your week and sleep debt',
              // Sleep is a tab, so this switches rather than stacks.
              onTap: () => context.go(AppRoutes.sleep),
            ),
          ],
        ),
        _Group(
          'FOOD',
          color: hx.domainNutrition,
          children: [
            _LinkRow(
              'Calories and macros',
              'This week against your target',
              onTap: () => context.push(AppRoutes.nutritionWeeklyStats),
            ),
          ],
        ),
        _Group(
          'BODY',
          color: hx.warning,
          children: [
            _LinkRow(
              'Weight and measurements',
              'Every entry and its chart',
              onTap: () => context.push(AppRoutes.measurements),
            ),
          ],
        ),
        _Group(
          'HOW THEY CONNECT',
          color: hx.secondary,
          twoColumns: isDesktop,
          children: const [_SleepVsRpeCard(), _HrVsTonnageCard()],
        ),
        const SizedBox(height: HxSpace.x5),
        const LabsEntryCard(),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(
    this.name, {
    required this.color,
    required this.children,
    this.twoColumns = false,
  });

  final String name;
  final Color color;
  final List<Widget> children;
  final bool twoColumns;

  Widget _column(Iterable<Widget> of) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in of.indexed) ...[
        if (i > 0) const SizedBox(height: HxSpace.x4),
        child,
      ],
    ],
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: HxSpace.x6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: context.hxTextOn(color),
            letterSpacing: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: HxSpace.x3),
        if (twoColumns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var side = 0; side < 2; side++) ...[
                if (side > 0) const SizedBox(width: HxSpace.x4),
                Expanded(
                  child: _column([
                    for (var i = side; i < children.length; i += 2) children[i],
                  ]),
                ),
              ],
            ],
          )
        else
          _column(children),
      ],
    ),
  );
}

/// A chart that lives on another page.
class _LinkRow extends StatelessWidget {
  const _LinkRow(this.title, this.line, {required this.onTap});

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return HxCard(
      onTap: onTap,
      padding: const EdgeInsets.all(HxSpace.x4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  line,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: hx.secondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: hx.secondary),
        ],
      ),
    );
  }
}
