import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';

/// What the Insights page says about patterns and trends. All of it is
/// composed from data already read for the page; nothing is written.
final insightNotesProvider = FutureProvider.autoDispose<InsightNotes>((
  ref,
) async {
  final inputs = ref.watch(dailyBriefInputsProvider.future);
  final brief = ref.watch(dailyBriefProvider.future);
  final patterns = ref.watch(personalPatternsProvider.future);
  return composeInsightNotes(
    inputs: await inputs,
    trends: (await brief).trends,
    patterns: await patterns,
  );
});
