import 'package:flutter/material.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/presentation/sheets/template_picker_sheet.dart';
import 'package:herculex/features/workouts/data/past_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/active_workout_view.dart';

/// Asks which template a finished workout was. Null when backed out of.
Future<WorkoutTemplateData?> pickTemplateOfPastWorkout(BuildContext context) =>
    TemplatePickerSheet.show(
      context,
      subtitle: 'Its sets are filled in. You can correct them next.',
    );

/// Opens the workout editor and returns once it has left the screen: its
/// fields save as they are taken down, which is after the pop.
Future<void> openPastWorkoutEditor(
  NavigatorState navigator,
  WorkoutSessionData session,
) async {
  final editor = MaterialPageRoute<void>(
    builder: (_) =>
        Scaffold(body: ActiveWorkoutView(session: session, isEditMode: true)),
  );
  await navigator.push(editor);
  await editor.completed;
}

/// Fills [sessionId] with the sets of [templateId], all done, and opens the
/// editor so what went differently can be corrected.
///
/// Takes no context: the screen that started it is often gone by then.
Future<void> fillPastWorkoutFromTemplate({
  required NavigatorState navigator,
  required PastWorkoutsRepository past,
  required int sessionId,
  required int templateId,
}) async {
  final session = await past.fillFromTemplate(sessionId, templateId);
  await openPastWorkoutEditor(navigator, session);
  await past.closeExercises(
    sessionId,
    caloriesKcal: session.caloriesBurned,
    // A set unticked in the editor was not done.
    tickFilled: false,
  );
}
