import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock_format.dart';

/// The user's 12-hour or 24-hour choice. It syncs between devices
/// (`SyncedPreferenceKeys`) and reaches every screen through
/// `ClockFormatScope`.
class ClockFormatNotifier extends Notifier<ClockFormat> {
  static const prefsKey = 'clock_format_v1';

  @override
  ClockFormat build() => ClockFormat.fromId(
    ref.watch(sharedPreferencesProvider).getString(prefsKey),
  );

  Future<void> set(ClockFormat format) async {
    await ref.read(sharedPreferencesProvider).setString(prefsKey, format.id);
    state = format;
  }
}

final clockFormatProvider = NotifierProvider<ClockFormatNotifier, ClockFormat>(
  ClockFormatNotifier.new,
);

/// Whether times are written on a 24-hour clock, for text built outside the
/// widget tree (insights, the evening notification).
final use24HourClockProvider = Provider<bool>(
  (ref) => use24hFor(
    ref.watch(clockFormatProvider),
    platformUses24h: PlatformDispatcher.instance.alwaysUse24HourFormat,
  ),
);
