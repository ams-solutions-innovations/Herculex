import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

class InAppNotificationState {
  final InAppNotificationItem? current;
  final List<InAppNotificationItem> queue;
  final bool isDismissing;

  const InAppNotificationState({
    this.current,
    this.queue = const [],
    this.isDismissing = false,
  });

  InAppNotificationState copyWith({
    InAppNotificationItem? current,
    bool clearCurrent = false,
    List<InAppNotificationItem>? queue,
    bool? isDismissing,
  }) {
    return InAppNotificationState(
      current: clearCurrent ? null : (current ?? this.current),
      queue: queue ?? this.queue,
      isDismissing: isDismissing ?? this.isDismissing,
    );
  }
}

class InAppNotificationNotifier extends StateNotifier<InAppNotificationState> {
  InAppNotificationNotifier({
    bool Function(InAppNotificationItem item)? isMoment,
  }) : _isMoment = isMoment ?? _never,
       super(const InAppNotificationState());

  /// Whether an item is shown as the PR moment in the current design.
  final bool Function(InAppNotificationItem item) _isMoment;

  static bool _never(InAppNotificationItem item) => false;

  Timer? _autoDismissTimer;

  /// Waits out the exit animation before the queue advances. A Timer rather
  /// than `Future.delayed` so [dispose] can cancel it.
  Timer? _advanceTimer;

  /// Post a new in-app notification / achievement.
  void show(InAppNotificationItem item) {
    // One set, one moment: its other records are on the summary.
    final group = item.group;
    if (group != null &&
        _isMoment(item) &&
        [?state.current, ...state.queue].any((q) => q.group == group)) {
      return;
    }
    if (state.current == null) {
      _display(item);
    } else {
      // Add to queue (avoid duplicates of exact same id)
      if (!state.queue.any((q) => q.id == item.id) &&
          state.current?.id != item.id) {
        state = state.copyWith(queue: [...state.queue, item]);
      }
    }
  }

  void _display(InAppNotificationItem item) {
    _autoDismissTimer?.cancel();
    Haptics.success();
    state = state.copyWith(current: item, isDismissing: false);

    final hold = _isMoment(item) ? kPrMomentHold : item.duration;
    _autoDismissTimer = Timer(hold, () {
      dismiss();
    });
  }

  /// Dismiss the currently visible notification and show next in queue if available.
  void dismiss() {
    _autoDismissTimer?.cancel();
    if (state.current == null) return;

    state = state.copyWith(isDismissing: true);

    // Wait for the exit animation to finish before advancing the queue.
    // Must match the overlay's _exitCtrl duration (collapse + fly-off).
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: 560), () {
      if (!mounted) return;
      if (state.queue.isNotEmpty) {
        final next = state.queue.first;
        final remaining = state.queue.sublist(1);
        state = InAppNotificationState(queue: remaining);
        _display(next);
      } else {
        state = const InAppNotificationState();
      }
    });
  }

  /// Immediate reset / cancel.
  void clear() {
    _autoDismissTimer?.cancel();
    state = const InAppNotificationState();
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _advanceTimer?.cancel();
    super.dispose();
  }
}

final inAppNotificationControllerProvider =
    StateNotifierProvider<InAppNotificationNotifier, InAppNotificationState>((
      ref,
    ) {
      return InAppNotificationNotifier(
        isMoment: (item) =>
            item.type.isRecord &&
            HxLook.of(ref.read(appDesignProvider)).livingMotion,
      );
    });
