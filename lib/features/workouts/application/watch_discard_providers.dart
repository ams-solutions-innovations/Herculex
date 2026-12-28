import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/watch_discard_questions.dart';

/// Workouts waiting for "keep or discard?" after the watch finished them.
final watchDiscardQuestionsProvider =
    StreamProvider<List<WatchDiscardQuestion>>(
      (ref) => WatchDiscardQuestions(ref.watch(appDatabaseProvider)).watch(),
    );

typedef WatchDiscardAnswer =
    Future<bool> Function(WatchDiscardQuestion question, bool keep);

final watchDiscardAnswerProvider = Provider<WatchDiscardAnswer>(
  (ref) => (question, keep) async {
    // Keeping goes through the workout sync, so it has to be listening.
    ref.read(wearWorkoutSyncServiceProvider);
    final questions = WatchDiscardQuestions(ref.read(appDatabaseProvider));
    return keep ? questions.keep(question) : questions.discard(question);
  },
);
