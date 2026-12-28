import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The watch arrangement, kept on this phone like the dashboard's.
class WatchLayoutNotifier extends StateNotifier<WatchLayout> {
  WatchLayoutNotifier(this._prefs) : super(_read(_prefs));

  static const prefsKey = 'watch_layout';

  final SharedPreferences _prefs;

  static WatchLayout _read(SharedPreferences prefs) {
    final saved = prefs.getString(prefsKey);
    if (saved == null) return WatchLayout.standard;
    try {
      final json = jsonDecode(saved);
      return json is Map<String, dynamic>
          ? WatchLayout.fromJson(json)
          : WatchLayout.standard;
    } on FormatException catch (e) {
      debugPrint('Unreadable watch layout, starting over: ${e.message}');
      return WatchLayout.standard;
    }
  }

  /// A change made on the phone.
  void edit(WatchLayout Function(WatchLayout layout) change) {
    // Past the last edit even when the watch's clock runs ahead of this one.
    final stamp = max(
      DateTime.now().millisecondsSinceEpoch,
      state.updatedAtEpochMs + 1,
    );
    _store(change(state).copyWith(updatedAtEpochMs: stamp));
  }

  /// What the watch says it was changed to.
  void adopt(WatchLayout other) {
    final newest = state.newer(other);
    if (!identical(newest, state)) _store(newest);
  }

  void _store(WatchLayout layout) {
    state = layout;
    unawaited(_prefs.setString(prefsKey, jsonEncode(layout.toJson())));
  }
}

final watchLayoutProvider =
    StateNotifierProvider<WatchLayoutNotifier, WatchLayout>(
      (ref) => WatchLayoutNotifier(ref.watch(sharedPreferencesProvider)),
    );

/// The `layout` message: the arrangement, what the phone wears and every set
/// of colours to choose from.
String encodeWatchLayout(WatchLayout layout, {required String phoneColours}) =>
    jsonEncode({
      ...layout.toJson(),
      'phoneColours': phoneColours,
      'palettes': watchPalettes(),
    });

/// Keeps the Apple Watch's copy current: at start, and whenever the
/// arrangement, the colour theme or the design changes.
final watchLayoutSyncProvider = Provider<void>((ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
  final message = encodeWatchLayout(
    ref.watch(watchLayoutProvider),
    phoneColours: watchPhoneColours(
      ref.watch(appColorThemeProvider),
      ref.watch(appDesignProvider),
    ),
  );
  unawaited(ref.watch(wearSyncServiceProvider).syncWatchLayout(message));
});
