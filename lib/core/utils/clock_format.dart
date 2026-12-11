import 'package:flutter/material.dart';

/// How the user wants times of day written: whatever the phone does
/// ([system]), or a 12-hour or 24-hour clock whatever the phone does.
enum ClockFormat {
  system('system'),
  twelveHour('12h'),
  twentyFourHour('24h');

  const ClockFormat(this.id);

  /// What is stored; never change one.
  final String id;

  /// An unknown or missing [id] is [system].
  static ClockFormat fromId(String? id) =>
      values.firstWhere((f) => f.id == id, orElse: () => system);

  String get label => switch (this) {
    system => 'System',
    twelveHour => '12-hour',
    twentyFourHour => '24-hour',
  };
}

/// Whether times are written on a 24-hour clock, given the user's choice and
/// what the phone does.
bool use24hFor(ClockFormat format, {required bool platformUses24h}) =>
    switch (format) {
      ClockFormat.system => platformUses24h,
      ClockFormat.twelveHour => false,
      ClockFormat.twentyFourHour => true,
    };

/// [minutes] after midnight (a scheduled start) as a time of day, on the
/// clock the app is set to.
String formatMinuteOfDay(BuildContext context, int minutes) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: (minutes ~/ 60) % 24, minute: minutes % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// [t] as a time of day, on the clock the app is set to: the user's
/// [ClockFormat] reaches here through `MediaQuery.alwaysUse24HourFormat`
/// (see `ClockFormatScope`). Never a hard-coded `HH:mm` pattern.
String formatClockTime(BuildContext context, DateTime t) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(t),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
