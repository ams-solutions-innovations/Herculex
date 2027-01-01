import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';

/// Starts the cooldowns of what its child shows: the subject on Home, the
/// subject and the calls on Insights. It draws nothing of its own.
class CoachRecordsShown extends ConsumerStatefulWidget {
  const CoachRecordsShown({
    super.key,
    required this.child,
    this.includeCalls = false,
    this.homeFocus = false,
  });

  final Widget child;
  final bool includeCalls;
  final bool homeFocus;

  @override
  ConsumerState<CoachRecordsShown> createState() => _CoachRecordsShownState();
}

class _CoachRecordsShownState extends ConsumerState<CoachRecordsShown> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(coachDayProvider, (_, next) {
      final day = next.valueOrNull;
      if (day != null) unawaited(_record(day));
    }, fireImmediately: true);
  }

  Future<void> _record(CoachDay day) async {
    final items = widget.includeCalls
        ? day.shown
        : [?(widget.homeFocus ? day.homeFocus : day.subject)];
    try {
      await ref.read(coachShownRecorderProvider)(items);
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('Coach cooldown not saved: $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
