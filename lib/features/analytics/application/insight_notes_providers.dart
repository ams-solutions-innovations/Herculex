import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/error/error_log.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

/// What the Insights page says about patterns and trends. All of it is
/// composed from data already read for the page; nothing is written.
final insightNotesProvider = FutureProvider.autoDispose<InsightNotes>((
  ref,
) async {
  final inputs = ref.watch(dailyBriefInputsProvider.future);
  final brief = ref.watch(dailyBriefProvider.future);
  // The pattern search is the one part that can be done without: if it
  // fails, the trends still show.
  final patterns = ref.watch(personalPatternsProvider.future).catchError((
    Object error,
    StackTrace stack,
  ) {
    ErrorLog.instance.record(error, source: 'insightNotes', stack: stack);
    return <PersonalPattern>[];
  });
  return composeInsightNotes(
    inputs: await inputs,
    trends: (await brief).trends,
    patterns: await patterns,
  );
});
