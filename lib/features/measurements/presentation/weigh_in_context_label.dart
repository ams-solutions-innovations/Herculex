import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/application/weigh_in_providers.dart';
import 'package:herculex/features/measurements/domain/weigh_in_context.dart';

/// "14:00 · Fasted · 19 h into your fast", or just the time when the fasts and
/// meals do not say. Nothing for a weigh-in with no time.
class WeighInContextLabel extends ConsumerWidget {
  const WeighInContextLabel({super.key, required this.measuredAt});

  final DateTime? measuredAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = measuredAt;
    if (at == null) return const SizedBox.shrink();
    final time = formatClockTime(context, at);
    final assessed =
        ref.watch(weighInContextProvider(at)).valueOrNull ??
        const WeighInContext.unknown();
    return Text(
      weighInLabelText(time, assessed),
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: context.hx.secondary),
    );
  }
}

/// The label for a weigh-in taken at [time] (already formatted).
String weighInLabelText(String time, WeighInContext ctx) {
  switch (ctx.state) {
    case WeighInState.fasted:
      final into = ctx.intoFast;
      if (into != null) return '$time · Fasted · ${_span(into)} into your fast';
      final since = ctx.sinceLastMeal;
      return since == null
          ? '$time · Fasted'
          : '$time · Fasted · ${_span(since)} since food';
    case WeighInState.fed:
      final since = ctx.sinceLastMeal;
      return since == null ? time : '$time · ${_span(since)} after food';
    case WeighInState.unknown:
      return time;
  }
}

String _span(Duration d) =>
    d.inHours >= 1 ? '${d.inHours} h' : '${d.inMinutes} min';
