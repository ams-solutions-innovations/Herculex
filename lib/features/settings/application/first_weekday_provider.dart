import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';

/// The day the user's week starts on, as a [DateTime] weekday
/// (`DateTime.monday` is 1 … `DateTime.sunday` is 7). Monday by default.
///
/// It decides where the week strips and calendars, "this week" volume, the
/// weekly streak and the sleep calendar begin. Stored and keyed weeks (weekly
/// reports, plan boards, carb cycling) stay on Monday so no saved data moves.
class FirstWeekdayNotifier extends Notifier<int> {
  static const prefsKey = 'first_weekday_v1';

  @override
  int build() {
    final stored = ref.watch(sharedPreferencesProvider).getInt(prefsKey);
    return stored != null &&
            stored >= DateTime.monday &&
            stored <= DateTime.sunday
        ? stored
        : DateTime.monday;
  }

  Future<void> set(int weekday) async {
    assert(weekday >= DateTime.monday && weekday <= DateTime.sunday);
    await ref.read(sharedPreferencesProvider).setInt(prefsKey, weekday);
    state = weekday;
  }
}

final firstWeekdayProvider = NotifierProvider<FirstWeekdayNotifier, int>(
  FirstWeekdayNotifier.new,
);
