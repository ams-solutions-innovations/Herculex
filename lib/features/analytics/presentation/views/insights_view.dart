import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/application/insight_notes_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_calls_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_hero_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_trend_rows.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_wins_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_sections.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_from_brief.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_records_shown.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_subject_card.dart';
import 'package:intl/intl.dart';

/// Insights: what today is about, up to three moves, what they should bring
/// and where things are heading. Every chart is one tap further, under "See
/// the numbers".
class InsightsView extends ConsumerWidget {
  const InsightsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final brief = ref.watch(dailyBriefProvider);
    final day = ref.watch(coachDayProvider).valueOrNull;
    // Read only where they are shown, and never waited for.
    final showsNotes = context.hxLook.insightNotes;
    final notes = showsNotes
        ? ref.watch(insightNotesProvider).valueOrNull
        : null;
    final today = ref.watch(clockProvider).now();

    return CoachRecordsShown(
      includeCalls: true,
      child: HxScreenShell(
        title: 'Insights',
        showBack: ModalRoute.of(context)?.canPop ?? false,
        children: [
          Text(
            DateFormat('EEEE d MMMM').format(today),
            style: theme.textTheme.labelMedium?.copyWith(
              color: context.hx.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: HxSpace.x3),
          ...brief.when(
            // A button changes what the page reads; keep it on screen meanwhile.
            skipLoadingOnReload: true,
            loading: () => const [
              SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (error, _) => [
              HxLoadError(error, message: "Couldn't put today together."),
            ],
            data: (data) => _sections(context, data, day, showsNotes, notes),
          ),
          const SizedBox(height: HxSpace.x4),
          OutlinedButton(
            onPressed: () => context.push(AppRoutes.insightsTrends),
            child: const Text('See the numbers · every chart, in one place →'),
          ),
          const SizedBox(height: HxSpace.x5),
        ],
      ),
    );
  }

  /// The hero: the coach list's top item. While that list is still loading,
  /// or could not be read, the brief's own subject stands in.
  Widget? _hero(DailyBrief brief, CoachDay? day) {
    final briefSubject = brief.subject;
    final cards = brief.story.length;
    if (day == null) {
      return briefSubject == null
          ? null
          : BriefHeroCard(subject: briefSubject, cards: cards);
    }
    final top = day.subject;
    if (top == null) return null;
    if (top.hasStory && briefSubject != null) {
      return BriefHeroCard(subject: briefSubject, cards: cards);
    }
    return CoachSubjectCard(item: top);
  }

  List<Widget> _sections(
    BuildContext context,
    DailyBrief brief,
    CoachDay? day,
    bool showsNotes,
    InsightNotes? notes,
  ) {
    if (brief.isNew) return const [BriefStartCard()];
    const gap = SizedBox(height: HxSpace.x5);
    final calls =
        day?.calls ??
        [
          for (final item in coachItemsFromBrief(brief))
            if (item.id.startsWith('brief:call:')) item,
        ];
    // "If all three go well" only reads true when those are the three shown.
    final shownIds = {for (final call in calls) call.id};
    final outlookHolds = brief.calls.every(
      (c) => shownIds.contains('brief:call:${c.domain.name}'),
    );
    return [
      if (_hero(brief, day) case final hero?) ...[hero, gap],
      if (calls.isNotEmpty) ...[
        Text(
          "Today's call",
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(
          '${switch (calls.length) {
            1 => 'One move',
            2 => 'Two moves',
            _ => 'Three moves',
          }}. Tap the button and the app does it.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.hx.secondary),
        ),
        const SizedBox(height: HxSpace.x3),
        BriefCallsList(calls: calls),
        gap,
      ],
      if (brief.expectations case final expectations? when outlookHolds) ...[
        BriefOutlookCard(expectations: expectations, calls: brief.calls),
        gap,
      ],
      if (brief.wins.isNotEmpty) ...[BriefWinsCard(wins: brief.wins), gap],
      if (showsNotes) ...[
        InsightPatternSection(patterns: notes?.patterns ?? const []),
        if (brief.trends.isNotEmpty)
          InsightTrendSection(
            trends: brief.trends,
            notes: notes?.trends ?? const {},
          ),
      ] else if (brief.trends.isNotEmpty)
        BriefTrendRows(trends: brief.trends),
    ];
  }
}
