import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The watch arrangement, kept on this phone like the dashboard's.
class WatchLayoutNotifier extends StateNotifier<WatchLayout> {
  WatchLayoutNotifier(this._prefs, this._clock) : super(_read(_prefs));

  static const prefsKey = 'watch_layout';

  final SharedPreferences _prefs;
  final Clock _clock;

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
      _clock.now().millisecondsSinceEpoch,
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
      (ref) => WatchLayoutNotifier(
        ref.watch(sharedPreferencesProvider),
        ref.watch(clockProvider),
      ),
    );

/// The phone's own workout options the watch follows. Only the phone changes
/// them.
typedef WatchTraining = ({
  bool restBetweenSets,
  bool restBetweenExercises,
  bool supersetScroll,
});

/// The `layout` message: the arrangement, the workout options, what the phone
/// wears and every set of colours to choose from.
String encodeWatchLayout(
  WatchLayout layout, {
  required String phoneColours,
  WatchTraining training = (
    restBetweenSets: true,
    restBetweenExercises: true,
    supersetScroll: true,
  ),
}) => jsonEncode({
  ...layout.toJson(),
  'training': {
    'restBetweenSets': training.restBetweenSets,
    'restBetweenExercises': training.restBetweenExercises,
    'supersetScroll': training.supersetScroll,
  },
  'phoneColours': phoneColours,
  'palettes': watchPalettes(),
  'choices': [
    for (final choice in watchColourChoices)
      {'id': choice.id, 'name': choice.name},
  ],
});

/// Takes what the member arranged on the watch, then tells the watch it landed.
final watchLayoutInboxProvider = Provider<void>((ref) {
  final service = ref.watch(wearSyncServiceProvider);
  WatchLayoutInbox.listen((commandJson) {
    final command = _decode(commandJson);
    final layout = _decode(command?['layout_json']);
    if (layout != null) {
      ref
          .read(watchLayoutProvider.notifier)
          .adopt(WatchLayout.fromJson(layout));
    }
    // An unreadable edit is acknowledged too, or the watch would keep sending it.
    if (command?['commandId'] case final String id) {
      unawaited(service.markWatchLayoutCommandApplied(id));
    }
  });
});

Map<String, dynamic>? _decode(Object? text) {
  if (text is! String) return null;
  try {
    final json = jsonDecode(text);
    return json is Map<String, dynamic> ? json : null;
  } on FormatException catch (e) {
    debugPrint('Unreadable watch layout command: ${e.message}');
    return null;
  }
}

/// Keeps the Apple Watch's copy current: at start, and whenever the
/// arrangement, a workout option, the colour theme or the design changes.
final watchLayoutSyncProvider = Provider<void>((ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
  ref.watch(watchLayoutInboxProvider);
  final hasRestTimer = ref.watch(restTimerEnabledProvider);
  final message = encodeWatchLayout(
    ref.watch(watchLayoutProvider),
    training: (
      restBetweenSets: hasRestTimer && ref.watch(restBetweenSetsProvider),
      restBetweenExercises:
          hasRestTimer && ref.watch(restBetweenExercisesProvider),
      supersetScroll: ref.watch(supersetAutoScrollProvider),
    ),
    phoneColours: watchPhoneColours(
      ref.watch(appColorThemeProvider),
      ref.watch(appDesignProvider),
    ),
  );
  unawaited(ref.watch(wearSyncServiceProvider).syncWatchLayout(message));
});
