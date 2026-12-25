import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';

/// Counts the sheets, dialogs and menus open over the app. The router holds it.
class OpenPopups extends NavigatorObserver {
  final ValueNotifier<int> count = ValueNotifier(0);

  void _add(Route<dynamic>? route, int by) {
    if (route is PopupRoute) count.value += by;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _add(route, 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _add(route, -1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _add(route, -1);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _add(oldRoute, -1);
    _add(newRoute, 1);
  }
}

final openPopupsProvider = Provider<OpenPopups>((ref) => OpenPopups());

/// True while a change of night would interrupt something: a running workout,
/// an open sheet or dialog, or typing.
final nightSwitchBlockedProvider =
    NotifierProvider.autoDispose<NightSwitchBlocked, bool>(
      NightSwitchBlocked.new,
    );

class NightSwitchBlocked extends AutoDisposeNotifier<bool> {
  @override
  bool build() {
    final popups = ref.watch(openPopupsProvider);
    final workout = ref.watch(activeSessionProvider).valueOrNull != null;
    bool busy() => workout || popups.count.value > 0 || _isTyping();

    var alive = true;
    // Both can change in the middle of a frame, so look just after it.
    void look() => scheduleMicrotask(() {
      if (alive) state = busy();
    });
    popups.count.addListener(look);
    FocusManager.instance.addListener(look);
    ref.onDispose(() {
      alive = false;
      popups.count.removeListener(look);
      FocusManager.instance.removeListener(look);
    });
    return busy();
  }

  bool _isTyping() =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>() !=
      null;
}

/// Night as the app shows it: follows the clock, but waits while something is
/// in the way. Choosing Auto applies what the clock says at once.
final appliedNightProvider = NotifierProvider.autoDispose<AppliedNight, bool>(
  AppliedNight.new,
);

class AppliedNight extends AutoDisposeNotifier<bool> {
  /// Called just before the clock changes the screen, while the old look is
  /// still on it.
  VoidCallback? beforeSwitch;

  bool _alive = false;

  @override
  bool build() {
    _alive = true;
    ref.onDispose(() => _alive = false);
    ref.listen(isNightNowProvider, (_, _) => _lookSoon());
    ref.listen(nightSwitchBlockedProvider, (_, _) => _lookSoon());
    return ref.read(isNightNowProvider);
  }

  // Providers can tell their listeners in the middle of a frame, and the old
  // look can only be kept between frames.
  void _lookSoon() => scheduleMicrotask(() {
    if (!_alive) return;
    final night = ref.read(isNightNowProvider);
    if (night == state || ref.read(nightSwitchBlockedProvider)) return;
    beforeSwitch?.call();
    state = night;
  });
}
