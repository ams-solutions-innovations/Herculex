import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/presentation/widgets/insights_entry_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/hercul/presentation/widgets/hercul_insights_card.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/labs/data/labs_ai_service.dart';
import 'package:herculex/features/labs/domain/labs_engine.dart';
import 'package:herculex/features/labs/domain/labs_experiment_templates.dart';
import 'package:herculex/features/labs/domain/labs_headline.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:share_plus/share_plus.dart';

part 'labs_view/_kit.part.dart';
part 'labs_view/_overview.part.dart';
part 'labs_view/_finding.part.dart';
part 'labs_view/_experiments.part.dart';
part 'labs_view/_experiment_dialogs.part.dart';
part 'labs_view/_logging.part.dart';
part 'labs_view/_library.part.dart';
part 'labs_view/_ai.part.dart';
part 'labs_view/_plain_words.part.dart';

class LabsEntryCard extends ConsumerWidget {
  const LabsEntryCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!labsEnabled) return const SizedBox.shrink();
    final consent = ref.watch(labsConsentProvider);
    final data = consent.enabled
        ? ref.watch(labsSnapshotProvider(30)).valueOrNull
        : null;
    Widget mark({double size = 40}) => cardMark(
      context,
      HxDoodleId.whatDoesThisMean,
      Icon(Icons.science_outlined, color: context.hx.primary),
      size: size,
    );
    const arrow = Icon(Icons.arrow_forward_rounded, size: 20);
    final text = Theme.of(context).textTheme;
    Widget name({required bool narrow}) => Text(
      'Herculex Labs',
      style: narrow ? text.titleSmall : text.titleMedium,
    );

    // A narrow Sage tile shows its sentence whole, a size down, and drops the
    // footer: there is no room for both.
    Widget body({required bool narrow}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (narrow) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [mark(size: 24), arrow],
          ),
          const SizedBox(height: 4),
          name(narrow: true),
          const SizedBox(height: 4),
        ] else ...[
          Row(
            children: [
              mark(),
              const SizedBox(width: 10),
              Expanded(child: name(narrow: false)),
              arrow,
            ],
          ),
          const SizedBox(height: 12),
        ],
        Text(
          !consent.enabled
              ? 'Discover what works for you. Your data, your personal laboratory.'
              : data?.findings
                        .where((f) => f.delta != null || f.q != null)
                        .firstOrNull
                        ?.title ??
                    "Still learning what's usual for you",
          style: narrow ? text.bodySmall : null,
          maxLines: narrow ? null : 3,
          overflow: narrow ? null : TextOverflow.ellipsis,
        ),
        if (!narrow) ...[
          const SizedBox(height: 8),
          Text(
            consent.enabled
                ? 'Local analysis · ${consent.categories.length} categories'
                : 'Optional · Private · Science informed',
            style: text.labelSmall,
          ),
        ],
      ],
    );

    Widget surface(Widget child, {EdgeInsets? padding}) => dashboardCard(
      accent: context.hx.primary,
      block: HxBlock.sand,
      padding: padding,
      onTap: () => context.push(AppRoutes.labs),
      child: child,
    );

    if (!context.hxLook.tintedCards) return surface(body(narrow: false));

    // A stack has a fixed height: shrink rather than overflow it.
    Widget fitted(Widget child) => LayoutBuilder(
      builder: (context, box) => !box.hasBoundedHeight
          ? child
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(width: box.maxWidth, child: child),
            ),
    );

    return LayoutBuilder(
      builder: (context, slot) {
        final narrow = slot.maxWidth - 2 * HxSpace.x5 < 180;
        // The lowest slot has room for the name only.
        if (slot.hasBoundedHeight && slot.maxHeight < 110) {
          return surface(
            fitted(
              Row(
                children: [
                  mark(size: narrow ? 20 : 24),
                  const SizedBox(width: HxSpace.x1),
                  Expanded(child: name(narrow: narrow)),
                  Icon(Icons.arrow_forward_rounded, size: narrow ? 16 : 20),
                ],
              ),
            ),
            padding: const EdgeInsets.all(HxSpace.x2),
          );
        }
        return surface(
          fitted(body(narrow: narrow)),
          padding: narrow
              ? const EdgeInsets.symmetric(
                  horizontal: HxSpace.x3,
                  vertical: HxSpace.x2,
                )
              : null,
        );
      },
    );
  }
}

class LabsView extends ConsumerStatefulWidget {
  const LabsView({super.key});
  @override
  ConsumerState<LabsView> createState() => _LabsViewState();
}

/// Labs in three tabs: Overview (what we found), Experiments and Reports.
/// Before Labs is set up it shows what it does and one way in.
class _LabsViewState extends ConsumerState<LabsView> {
  static const _tabs = ['Overview', 'Experiments', 'Reports'];

  int days = 30;
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(labsConsentProvider);
    if (!labsEnabled) {
      return const HxScreenShell(
        title: 'Herculex Labs',
        children: [Text('Labs is disabled in this build.')],
      );
    }
    final result = consent.enabled
        ? ref.watch(labsSnapshotProvider(days))
        : null;
    return _LabsTheme(
      child: HxScreenShell(
        title: 'Herculex Labs',
        titleIcon: Icons.science_outlined,
        actions: [
          IconButton(
            tooltip: 'Privacy & categories',
            onPressed: () => _settings(context, ref),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
        children: [
          const HerculInsightsCard(),
          const SizedBox(height: 16),
          const InsightsEntryCard(gapBelow: 16),
          if (result == null)
            ..._intro(context)
          else ...[
            HxTopTabs(
              labels: _tabs,
              index: tab,
              onChanged: (i) => setState(() => tab = i),
            ),
            const SizedBox(height: 16),
            result.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Column(
                children: [
                  const Text(
                    'Labs could not load your records. Your existing logs are safe.',
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(labsSnapshotProvider(days)),
                    child: const Text('Try again'),
                  ),
                ],
              ),
              data: (snapshot) => switch (tab) {
                1 => _ExperimentsTab(snapshot: snapshot),
                2 => _ReportsTab(snapshot: snapshot),
                _ => _OverviewTab(
                  consent: consent,
                  snapshot: snapshot,
                  days: days,
                  onDays: (d) => setState(() => days = d),
                  onOpenExperiments: () => setState(() => tab = 1),
                ),
              },
            ),
          ],
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  /// Before consent: the promise, three reasons, and the way in.
  List<Widget> _intro(BuildContext context) {
    final hx = context.hx;
    return [
      _HeroCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Kicker(
              icon: Icons.lock_outline_rounded,
              text: 'ON-DEVICE ANALYSIS',
              color: hx.primaryText,
            ),
            const SizedBox(height: 10),
            Text(
              'Learn what works for your body.',
              style: _labsDisplay(
                context,
                26,
                letterSpacing: -0.5,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Herculex connects your training, recovery and daily habits and '
              'shows you the patterns.',
              style: TextStyle(
                color: hx.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: HxRadius.lgAll),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: () => _settings(context, ref),
                icon: const Icon(Icons.science_outlined),
                label: const Text('Set up my Labs'),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      for (final (icon, text) in const [
        (
          Icons.insights_rounded,
          'See what changed in your training, sleep and body over time.',
        ),
        (
          Icons.lock_outline_rounded,
          'Private: everything is analysed on your phone.',
        ),
        (Icons.tune_rounded, 'You choose which categories are included.'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              _IconTile(icon: icon, color: hx.primaryText),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// Average calendar coverage across recorded metrics, 0..1.
double _coverage(LabsSnapshot s) {
  final nonempty = s.findings
      .where((f) => f.points.isNotEmpty && f.p == null)
      .toList();
  return nonempty.isEmpty
      ? 0.0
      : nonempty.fold(0.0, (sum, f) => sum + f.coverage) / nonempty.length;
}

Widget _quality(BuildContext context, LabsSnapshot s) {
  final average = _coverage(s);
  return HxCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Data coverage', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        LinearProgressIndicator(value: average),
        const SizedBox(height: 8),
        Text(
          '${(average * 100).round()}% average calendar coverage across recorded metrics',
        ),
        const SizedBox(height: 5),
        const Text(
          'Training is not expected every day. Coverage describes availability, not a health score.',
        ),
      ],
    ),
  );
}
