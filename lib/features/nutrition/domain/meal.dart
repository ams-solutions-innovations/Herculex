import 'package:flutter/material.dart';

enum Meal {
  breakfast,
  lunch,
  dinner,
  snack;

  String get label => switch (this) {
    Meal.breakfast => 'Breakfast',
    Meal.lunch => 'Lunch',
    Meal.dinner => 'Dinner',
    Meal.snack => 'Snacks',
  };

  IconData get icon => switch (this) {
    Meal.breakfast => Icons.free_breakfast_outlined,
    Meal.lunch => Icons.lunch_dining,
    Meal.dinner => Icons.dinner_dining,
    Meal.snack => Icons.cookie_outlined,
  };

  static Meal fromName(String name) =>
      Meal.values.firstWhere((m) => m.name == name, orElse: () => Meal.snack);

  /// The meal a log made at [time] most likely belongs to, for entry points
  /// with no meal context (home-screen widgets): breakfast 04:00–10:59, lunch
  /// 11:00–15:59, dinner 16:00–21:59, otherwise a snack.
  static Meal forTimeOfDay(DateTime time) => switch (time.hour) {
    >= 4 && < 11 => Meal.breakfast,
    >= 11 && < 16 => Meal.lunch,
    >= 16 && < 22 => Meal.dinner,
    _ => Meal.snack,
  };
}

String dateIso(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final dd = d.day.toString().padLeft(2, '0');
  return '$y-$m-$dd';
}

DateTime parseDateIso(String s) {
  try {
    final parsed = DateTime.tryParse(s);
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }
    final parts = s.split('-');
    if (parts.length >= 3) {
      return DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2].split('T').first),
      );
    }
  } catch (_) {}
  return DateTime.now();
}
