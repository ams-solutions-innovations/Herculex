import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';

/// What the Home card is written from, read out of providers the app already
/// has. A loading or failed source counts as "no data" for its field: this
/// provider never throws and is never loading.
final homeGreetingInputProvider = Provider.autoDispose<HomeGreetingInput>((
  ref,
) {
  final now = ref.watch(clockProvider).now();
  final today = DateTime(now.year, now.month, now.day);

  // Home stays open all day: read again at the top of every minute, so the
  // time of day, the band and the drawing never go stale.
  final tick = Timer(
    Duration(seconds: 60 - now.second, milliseconds: -now.millisecond),
    ref.invalidateSelf,
  );
  ref.onDispose(tick.cancel);

  final name = ref.watch(profileProvider).valueOrNull?.name?.trim() ?? '';
  final firstName = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;

  final hours = ref.watch(todaySleepProvider).valueOrNull?.totalHours;
  final sleepMinutes = hours == null || hours <= 0
      ? null
      : (hours * 60).round();

  // No training load yet reads as a perfect 100%; that is "nothing known",
  // not good news, so it stays out of the card.
  final cns = ref.watch(cnsTrendsProvider).valueOrNull;
  final hasLoad =
      cns != null && (cns.acuteWeeklyLoad > 0 || cns.chronicWeeklyLoad > 0);
  final readiness = hasLoad ? cns.readiness * 100 : null;

  final scheduled =
      (ref.watch(todaysScheduledWorkoutsProvider).valueOrNull ?? const [])
          .where((w) => !(w.programDay?.isRest ?? false))
          .toList();
  final pending = scheduled.where((w) => !w.isDone).firstOrNull;

  final remaining = ref.watch(remainingCaloriesProvider);
  final targets =
      ref.watch(effectiveTargetsProvider(today)).valueOrNull ??
      ref.watch(baselineTargetsProvider);
  final eaten = ref.watch(dailyTotalsProvider(today)).valueOrNull;
  final proteinLeft = targets == null
      ? null
      : math.max(0, targets.proteinG - (eaten?.proteinG ?? 0));

  return HomeGreetingInput(
    now: now,
    firstName: firstName,
    sleepMinutes: sleepMinutes,
    readiness: readiness,
    plannedWorkout: pending?.title,
    workoutDone: pending == null && scheduled.any((w) => w.isDone),
    kcalLeft: remaining?.remaining,
    proteinLeftG: proteinLeft,
  );
});

final homeGreetingProvider = Provider.autoDispose<HomeGreeting>(
  (ref) => composeHomeGreeting(ref.watch(homeGreetingInputProvider)),
);
