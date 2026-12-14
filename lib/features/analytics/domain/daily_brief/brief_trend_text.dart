/// What a trend page says: the heading, what changed, when the goal arrives
/// and what to do about it.
library;

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:intl/intl.dart';

/// Beyond this many days a stretch is counted in months.
const _monthsFrom = 112;

String trendTitle(TrendSource source) => switch (source.kind) {
  TrendKind.weight => 'Body weight',
  TrendKind.lift => '${source.label} · estimated max',
  TrendKind.sleep => 'Sleep · nightly average',
  TrendKind.protein => 'Protein · daily average',
  TrendKind.restingHr => 'Resting heart rate',
};

/// "−1.6 kg over 4 weeks. If you keep this up: 79.8 kg by 11 Jan."
String trendSubline(TrendRead read) {
  final days = read.points.first.date.calendarDaysUntil(read.points.last.date);
  final period = days > _monthsFrom
      ? '${(days / 30.4).round()} months'
      : '${(days / 7).round()} weeks';
  final changed = '${read.source.formatChange(read.change)} over $period.';
  final forecast = read.forecast;
  if (forecast == null) return changed;
  return '$changed If you keep this up: '
      '${read.source.format(forecast.value)} by '
      '${DateFormat('d MMM').format(forecast.date)}.';
}

/// The third stat tile.
String goalByLabel(TrendRead read) {
  final goal = read.source.goal;
  if (goal == null) return 'No goal set';
  if (_reached(read)) return 'Reached';
  final by = read.goalBy;
  if (by != null) {
    final sameYear = by.year == read.points.last.date.year;
    return DateFormat(sameYear ? 'd MMM' : 'd MMM y').format(by);
  }
  return switch (read.status) {
    TrendStatus.flat => 'Not moving',
    TrendStatus.bad => 'Moving away',
    _ => read.forecast == null ? 'Too early' : 'Over a year',
  };
}

/// At or past the goal. A goal weight counts once the line has crossed it.
bool _reached(TrendRead read) {
  final goal = read.source.goal;
  if (goal == null) return false;
  if (read.source.goalIsFloor) return read.latest >= goal;
  return read.status == TrendStatus.good &&
      (goal - read.latest) * read.perWeek <= 0;
}

/// What happened, why it matters and what to do.
String trendMeaning(TrendRead read) {
  final source = read.source;
  final pace = source.format(read.perWeek.abs());
  final reached = _reached(read);
  return switch ((source.kind, read.status)) {
    (TrendKind.weight, TrendStatus.good) =>
      'Your weight is moving toward your goal by about $pace a week. Keep '
          'doing what you are doing.',
    (TrendKind.weight, TrendStatus.bad) =>
      'Your weight is moving away from your goal by about $pace a week. '
          'Check your calorie target on the Food page.',
    (TrendKind.weight, TrendStatus.flat) =>
      source.goal == null
          ? 'Your weight is holding steady.'
          : 'Your weight has not moved. To get it moving, your calories need '
                'to change.',
    (TrendKind.weight, TrendStatus.neutral) =>
      'Your weight is ${read.change > 0 ? 'up' : 'down'} about $pace a week. '
          'Set a goal weight to see whether that is the way you want it.',
    (TrendKind.lift, TrendStatus.good) =>
      'This lift is getting stronger. Keep the training days and the sleep '
          'that got you here.',
    (TrendKind.lift, TrendStatus.flat) =>
      'This lift has stopped moving. Aim for one more rep next time, and '
          'sleep well the night before.',
    (TrendKind.lift, _) =>
      'This lift is down. That often follows short sleep or too little food, '
          'so fix those before adding weight.',
    (TrendKind.sleep, TrendStatus.good) =>
      reached
          ? 'You are getting the sleep you need. Keep the same bedtime.'
          : 'You are sleeping more than you were. Keep going until you reach '
                'what you need.',
    (TrendKind.sleep, TrendStatus.flat) =>
      reached
          ? 'You are getting the sleep you need.'
          : 'Your nights are about the same. An earlier bedtime is what moves '
                'this.',
    (TrendKind.sleep, _) =>
      'You are sleeping less than you were, and recovery pays for it. Go to '
          'bed earlier tonight.',
    (TrendKind.protein, TrendStatus.good) =>
      reached
          ? 'You are hitting your protein. That is what your training is '
                'built from.'
          : 'You are eating more protein than you were. Keep going until you '
                'reach your target.',
    (TrendKind.protein, TrendStatus.flat) =>
      reached
          ? 'Your protein is where it should be.'
          : 'Your protein is holding steady under your target. Add one '
                'protein-rich snack a day.',
    (TrendKind.protein, _) =>
      'You are eating less protein than you were. Add one protein-rich meal a '
          'day.',
    (TrendKind.restingHr, TrendStatus.good) =>
      'Your resting heart rate is coming down, which usually means you are '
          'getting fitter.',
    (TrendKind.restingHr, TrendStatus.flat) =>
      'Your resting heart rate is holding steady. A sudden jump would be '
          'worth a rest day.',
    (TrendKind.restingHr, _) =>
      'Your resting heart rate is up. That often follows hard weeks, illness '
          'or short sleep, so go easier for a few days.',
  };
}
