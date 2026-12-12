import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/services/platform/widget_appearance.dart';

/// Pushes nutrition and fitness data to the Android home-screen widgets.
///
/// Data is written to SharedPreferences via a MethodChannel so that each
/// [AppWidgetProvider] can read it synchronously in [onUpdate]. After writing,
/// the channel call also triggers [AppWidgetManager.updateAppWidget] for every
/// registered widget instance on the Kotlin side.
class WidgetSyncService {
  /// [enabled] defaults to whether the platform has home-screen widgets at
  /// all; off (the web), every call is a no-op instead of a
  /// `MissingPluginException`.
  WidgetSyncService({Clock clock = const SystemClock(), bool? enabled})
    : _clock = clock,
      _enabled = enabled ?? PlatformCapabilities.current().hasHomeWidgets;

  final Clock _clock;
  final bool _enabled;

  /// The last payload of each widget, so a home screen blanked for a
  /// signed-out phone can be put back when the same data is in use again.
  /// Static, like [_blocked]: every part of the app pushes through its own
  /// instance.
  static final _latest = <String, ({String method, Object? arguments})>{};
  static bool _blocked = false;

  /// Blanks the home screen and sends nothing more until [unblock]. A
  /// signed-out phone shows nothing of its data there either.
  Future<void> block() async {
    if (!_enabled) return;
    _blocked = true;
    await _clearHomeScreen();
  }

  /// Puts back what [block] took off the home screen.
  Future<void> unblock() async {
    if (!_enabled || !_blocked) return;
    _blocked = false;
    for (final payload in [..._latest.values]) {
      try {
        await _channel.invokeMethod(payload.method, payload.arguments);
      } on PlatformException catch (e) {
        debugPrint('[WidgetSync] ${payload.method} failed: ${e.message}');
      }
    }
  }

  Future<void> _send(String method, Object? arguments, {String? slot}) async {
    _latest[slot ?? method] = (method: method, arguments: arguments);
    if (_blocked) return;
    await _channel.invokeMethod(method, arguments);
  }

  static const _channel = MethodChannel('com.ams.herculex/widget');

  /// Local day number the data being pushed belongs to.
  ///
  /// Stored alongside every payload so the Kotlin providers can tell "synced
  /// today" from "left over from yesterday" and render their `—` placeholder
  /// instead of stale numbers. Goes through [Clock] so tests can pin the day.
  /// Built via [DateTime.utc] so the result is the plain calendar-date day
  /// number, independent of the device's UTC offset. The Kotlin side derives
  /// the same number from a local midnight plus its zone/DST offset.
  int get _epochDay {
    final now = _clock.now();
    return DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  }

  /// Sync full nutrition data (calories goal, food, exercise, remaining, and macros)
  /// to the home-screen widgets.
  Future<void> syncNutrition({
    required int baseGoalKcal,
    required int foodKcal,
    required int exerciseKcal,
    required int remainingKcal,
    required int carbsCurrent,
    required int carbsTarget,
    required int fatCurrent,
    required int fatTarget,
    required int proteinCurrent,
    required int proteinTarget,
  }) async {
    if (!_enabled) return;
    try {
      await _send('syncNutrition', {
        'baseGoalKcal': baseGoalKcal,
        'foodKcal': foodKcal,
        'exerciseKcal': exerciseKcal,
        'remainingKcal': remainingKcal,
        'carbsCurrent': carbsCurrent,
        'carbsTarget': carbsTarget,
        'fatCurrent': fatCurrent,
        'fatTarget': fatTarget,
        'proteinCurrent': proteinCurrent,
        'proteinTarget': proteinTarget,
        'epochDay': _epochDay,
      });
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] syncNutrition failed: ${e.message}');
    }
  }

  /// Sync macro data (carbs, fat, protein) to the three macro pill widgets.
  Future<void> syncMacros({
    required int carbsCurrent,
    required int carbsTarget,
    required int fatCurrent,
    required int fatTarget,
    required int proteinCurrent,
    required int proteinTarget,
  }) async {
    if (!_enabled) return;
    try {
      await _send('syncMacros', {
        'carbsCurrent': carbsCurrent,
        'carbsTarget': carbsTarget,
        'fatCurrent': fatCurrent,
        'fatTarget': fatTarget,
        'proteinCurrent': proteinCurrent,
        'proteinTarget': proteinTarget,
        'epochDay': _epochDay,
      });
    } on PlatformException catch (e) {
      // Widget sync is non-critical — log and continue.
      debugPrint('[WidgetSync] syncMacros failed: ${e.message}');
    }
  }

  /// Sync CNS readiness data to the CNS pill widget.
  Future<void> syncCns({
    required int readinessPct,
    required String status,
  }) async {
    if (!_enabled) return;
    try {
      await _send('syncCns', {
        'readinessPct': readinessPct,
        'status': status,
        'epochDay': _epochDay,
      });
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] syncCns failed: ${e.message}');
    }
  }

  /// Sync recovery to the Recovery widget.
  ///
  /// [scorePct] is the average recovery across all muscle groups (0–100), or
  /// -1 when there's nothing to score yet. [muscles] are the most fatigued
  /// groups, worst first, as (name, recovery score 0–100).
  Future<void> syncRecovery({
    required int scorePct,
    List<(String, int)> muscles = const [],
  }) async {
    if (!_enabled) return;
    try {
      await _send('syncRecovery', {
        'scorePct': scorePct,
        'muscles': [
          for (final (name, score) in muscles) {'name': name, 'score': score},
        ],
        'epochDay': _epochDay,
      });
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] syncRecovery failed: ${e.message}');
    }
  }

  /// Sync the running fast to the Fasting widget. The widget computes the
  /// clock itself, so this only needs to run when the session changes.
  ///
  /// Pass a null [startedAt] when no fast is running, and a null
  /// [targetSeconds] for a Quick Fast. [planLabel] is the badge, e.g. "16:8".
  Future<void> syncFasting({
    required DateTime? startedAt,
    required int? targetSeconds,
    required String? planLabel,
  }) async {
    if (!_enabled) return;
    try {
      await _send('syncFasting', {
        'startedAtMs': startedAt?.millisecondsSinceEpoch,
        'targetSeconds': targetSeconds,
        'planLabel': planLabel,
      });
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] syncFasting failed: ${e.message}');
    }
  }

  /// Last payload sent per [syncWidgetData] key, so unchanged rebuilds
  /// don't redraw every widget.
  static final _lastData = <String, String>{};

  /// Push the payload for one of the training/body/habit widgets. [key]
  /// names the widget (see `HxWidgetProvider.DATA_PROVIDERS`); values are
  /// display-ready strings, so units and locale formatting stay in Dart.
  /// A null [data] clears it back to the widget's empty state.
  Future<void> syncWidgetData(String key, Map<String, Object?>? data) async {
    if (!_enabled) return;
    final encoded = jsonEncode(data);
    if (_lastData[key] == encoded) return;
    try {
      await _send('syncWidgetData', {
        'key': key,
        'data': data,
      }, slot: 'syncWidgetData:$key');
      if (!_blocked) _lastData[key] = encoded;
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] syncWidgetData($key) failed: ${e.message}');
    }
  }

  /// Sync the selected app theme so the widgets draw with the same
  /// [HxColors]. Both palettes are sent so a `system` [mode] can follow the
  /// device's dark setting without the app running.
  ///
  /// [transparency] (1-3) and [shape] are the user's Widgets settings; the
  /// Kotlin side applies the shape to the 2x1 widgets only.
  Future<void> syncTheme({
    required ThemeMode mode,
    required HxColors dark,
    required HxColors light,
    int transparency = WidgetAppearance.defaultTransparency,
    WidgetCornerShape shape = WidgetCornerShape.squircle,
  }) async {
    if (!_enabled) return;
    Map<String, int> palette(HxColors c) => {
      'surface': c.surfaceContainerLowest.toARGB32(),
      'surfaceVariant': c.surfaceVariant.toARGB32(),
      'outlineVariant': c.outlineVariant.toARGB32(),
      'onSurface': c.onSurface.toARGB32(),
      'secondary': c.secondary.toARGB32(),
      'primary': c.primary.toARGB32(),
      'onPrimary': c.onPrimary.toARGB32(),
      'kcal': c.macroKcal.toARGB32(),
      'protein': c.macroProtein.toARGB32(),
      'carbs': c.macroCarbs.toARGB32(),
      'fat': c.macroFat.toARGB32(),
      'success': c.success.toARGB32(),
      'warning': c.warning.toARGB32(),
      'danger': c.danger.toARGB32(),
      'recovery': c.domainRecovery.toARGB32(),
      'fasting': c.domainFasting.toARGB32(),
      'nutrition': c.domainNutrition.toARGB32(),
    };

    try {
      await _send('syncTheme', {
        'mode': switch (mode) {
          ThemeMode.dark => 'dark',
          ThemeMode.light => 'light',
          ThemeMode.system => 'system',
        },
        'dark': palette(dark),
        'light': palette(light),
        'transparency': transparency,
        'shape': shape.name,
      });
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] syncTheme failed: ${e.message}');
    }
  }

  /// Clears all cached home-screen widget payloads so wiped or deleted user
  /// data cannot linger on the launcher screen, nor come back on [unblock].
  Future<void> clearAll() async {
    if (!_enabled) return;
    _latest.clear();
    await _clearHomeScreen();
  }

  Future<void> _clearHomeScreen() async {
    _lastData.clear();
    try {
      await _channel.invokeMethod('clearAll');
    } on PlatformException catch (e) {
      debugPrint('[WidgetSync] clearAll failed: ${e.message}');
    } on MissingPluginException {
      // Headless unit tests do not register platform channels.
    } catch (_) {
      // Safe no-op when Flutter bindings are not initialized in pure Dart tests.
    }
  }
}
