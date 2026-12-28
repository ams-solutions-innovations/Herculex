import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/features/workouts/application/watch_discard_providers.dart';
import 'package:herculex/features/workouts/data/watch_discard_questions.dart';

/// Asks "keep or discard?" wherever the person is when the watch delivers a
/// finish for a workout they discarded here.
class WatchDiscardQuestionHost extends ConsumerStatefulWidget {
  const WatchDiscardQuestionHost({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<WatchDiscardQuestionHost> createState() =>
      _WatchDiscardQuestionHostState();
}

class _WatchDiscardQuestionHostState
    extends ConsumerState<WatchDiscardQuestionHost> {
  bool _asking = false;

  /// Already put to the person in this run. The list clears a moment after an
  /// answer, and a question closed without one waits for the next start.
  final _asked = <String>{};

  Future<void> _ask(WatchDiscardQuestion question) async {
    final context = widget.navigatorKey.currentContext;
    if (_asking || !mounted || context == null) return;
    _asking = true;
    _asked.add(question.entityId);
    final answer = ref.read(watchDiscardAnswerProvider);
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _WatchDiscardDialog(question.workoutName),
    );
    if (keep != null && !await answer(question, keep) && mounted) {
      AppNotice.showWith(
        ref,
        'You will be asked again next time.',
        title: 'Could not save the workout',
        kind: AppNoticeKind.error,
      );
    }
    _asking = false;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(watchDiscardQuestionsProvider).asData?.value ?? [];
    final next = open.where((q) => !_asked.contains(q.entityId)).firstOrNull;
    if (next != null && !_asking) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask(next));
    }
    return widget.child;
  }
}

class _WatchDiscardDialog extends StatelessWidget {
  const _WatchDiscardDialog(this.workoutName);

  final String workoutName;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Finished on your watch'),
    content: Text(
      '$workoutName was finished on your watch, but you discarded it on the '
      'phone.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Discard it'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Keep it'),
      ),
    ],
  );
}
