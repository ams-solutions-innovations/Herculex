/// One ranked list for the whole app: what the Home line, the Insights hero,
/// Today's call and the morning story all read.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_from_brief.dart';
import 'package:herculex/features/coach/domain/coach_from_hercul.dart';
import 'package:herculex/features/coach/domain/coach_from_labs.dart';
import 'package:herculex/features/coach/domain/coach_from_sleep.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/hercul/application/hercul_providers.dart';
import 'package:herculex/features/hercul/data/hercul_repository.dart';
import 'package:herculex/features/hercul/domain/hercul_engine.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';

/// How far back Labs looks for something worth saying.
const _labsDays = 30;

/// When each cooldown key was last shown. Read again each day, so a message
/// shown yesterday is quiet today without the app being restarted.
final coachLogProvider = FutureProvider.autoDispose<Map<String, DateTime>>((
  ref,
) {
  ref.watch(localDayProvider);
  return ref.watch(herculRepositoryProvider).fetchMessageLog();
});

/// Hercul's rules, with no cooldown applied: the coach list keeps the
/// cooldowns, so a message shown today does not vanish from today's list.
final coachHerculMessagesProvider =
    FutureProvider.autoDispose<List<HerculMessage>>((ref) async {
      final rules = await ref.watch(herculRulesProvider.future);
      final context = await ref.watch(herculContextProvider.future);
      final profile = await ref.watch(profileProvider.future);
      return HerculEngine.evaluate(
        context: context,
        rules: rules,
        tone: HerculTone.fromId(profile?.herculTone),
        limit: 50,
        onePerDomain: false,
      );
    });

/// A source that cannot be read leaves its items out; it never takes the
/// others down with it.
Future<List<CoachItem>> _source(
  String name,
  Future<List<CoachItem>> Function() read,
) async {
  try {
    return await read();
  } on Exception catch (e) {
    if (kDebugMode) debugPrint('Coach source "$name" skipped: $e');
    return const [];
  }
}

final coachItemsProvider = FutureProvider.autoDispose<List<CoachItem>>((
  ref,
) async {
  // The sleep day's report: at 00:30 it is still the evening's.
  final todayIso = dateIso(ref.watch(sleepDayProvider).date);
  final lists = await Future.wait([
    _source(
      'brief',
      () async =>
          coachItemsFromBrief(await ref.watch(dailyBriefProvider.future)),
    ),
    _source('sleep', () async {
      final report = await ref.watch(
        sleepIntelligenceProvider(todayIso).future,
      );
      return coachItemsFromSleep(
        report.insights,
        open: const CoachOpenRoute('Open Sleep', AppRoutes.sleep),
      );
    }),
    _source(
      'hercul',
      () async => coachItemsFromHercul(
        await ref.watch(coachHerculMessagesProvider.future),
      ),
    ),
    _source('labs', () async {
      final snapshot = await ref.watch(labsSnapshotProvider(_labsDays).future);
      return coachItemsFromLabs(
        snapshot,
        open: const CoachOpenRoute('Open Labs', AppRoutes.labs),
      );
    }),
  ]);
  return [for (final list in lists) ...list];
});

/// Today's subject and Today's call.
final coachDayProvider = FutureProvider.autoDispose<CoachDay>((ref) async {
  final items = await ref.watch(coachItemsProvider.future);
  final log = await ref.watch(coachLogProvider.future);
  return CoachDay.rank(
    items,
    now: ref.watch(clockProvider).now(),
    lastShown: log,
  );
});

/// Where the morning story opens: the four-card story when today's subject
/// has one, otherwise Insights.
final coachStoryRouteProvider = FutureProvider.autoDispose<String>((ref) async {
  final day = await ref.watch(coachDayProvider.future);
  return day.subject?.hasStory == true
      ? AppRoutes.insightsStory
      : AppRoutes.insights;
});

/// Remembers that [items] were shown today, so their cooldowns start. Writes
/// the same day twice are the same write.
final coachShownRecorderProvider =
    Provider<Future<void> Function(Iterable<CoachItem>)>(
      (ref) => (items) async {
        final repo = ref.read(herculRepositoryProvider);
        final now = ref.read(clockProvider).now();
        final keys = {for (final item in items) item.cooldownKey};
        for (final key in keys) {
          await repo.logFired(key, now);
        }
      },
    );
