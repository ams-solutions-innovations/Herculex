import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';

enum InsightKind {
  strain,
  lastNight,
  debt,
  hrvTrend,
  pattern,
  rhythm,
  trial,
  calibrating,
}

/// How sure the wording is allowed to sound: [measured] is a number from the
/// night, [pattern] a difference in the user's own history, [possibility]
/// something that might go with what moved.
enum InsightCertainty { measured, pattern, possibility }

/// One finding for the sleep page. Higher [priority] shows first.
class SleepInsight {
  const SleepInsight({
    required this.id,
    required this.kind,
    required this.certainty,
    required this.priority,
    required this.title,
    required this.body,
    this.evidence = const [],
    this.suggestion,
    this.research,
    this.trialExposure,
  });

  final String id;
  final InsightKind kind;
  final InsightCertainty certainty;
  final int priority;
  final String title;
  final String body;

  /// The numbers behind the finding, one line each.
  final List<String> evidence;
  final String? suggestion;
  final ResearchNote? research;

  /// The exposure a "try it for 10 nights" trial would change, set when the
  /// user's own data says it goes with worse sleep.
  final DayExposure? trialExposure;

  /// Every sentence the insight shows.
  List<String> get texts => [
    title,
    body,
    ...evidence,
    ?suggestion,
    ?research?.text,
  ];
}
