import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/features/programs/application/lighter_session.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';
import 'package:herculex/features/programs/presentation/sheets/lighter_session_sheet.dart';

/// The whole "make today lighter" moment for [state]'s session: preview the
/// real sets, ask once, write one undoable change. Every screen that offers it
/// calls this, so they cannot drift apart. Resolves to true when the session
/// was changed.
Future<bool> offerLighterSession(
  BuildContext context,
  WidgetRef ref, {
  required RecoveryAdjustmentState state,
  required double volumeFactor,
  required String reason,
}) async {
  // Taken before any wait: the page may rebuild without this button.
  final notices = AppNotice.of(context);
  final controller = ref.read(lighterSessionControllerProvider);
  try {
    final preview = await controller.preview(
      state,
      volumeFactor: volumeFactor,
      reason: reason,
    );
    if (!context.mounted) return false;
    if (preview == null) {
      notices.show(
        "Nothing to trim in today's session.",
        kind: AppNoticeKind.info,
      );
      return false;
    }
    final done = await LighterSessionSheet.show(
      context,
      preview: preview,
      onConfirm: () => controller.apply(preview),
    );
    if (done) Haptics.medium();
    return done;
  } on Object {
    notices.show(
      'Could not change today. Please try again.',
      kind: AppNoticeKind.error,
    );
    return false;
  }
}

/// Puts back the sets the lighter session took. Resolves to true when done.
Future<bool> undoLighterSession(
  BuildContext context,
  WidgetRef ref, {
  required RecoveryAdjustmentState state,
}) async {
  final notices = AppNotice.of(context);
  final controller = ref.read(lighterSessionControllerProvider);
  try {
    await controller.undo(state);
    Haptics.medium();
    return true;
  } on AdaptationStaleException catch (e) {
    notices.show(e.toString(), kind: AppNoticeKind.error);
  } on Object {
    notices.show(
      'Could not undo this. Please try again.',
      kind: AppNoticeKind.error,
    );
  }
  return false;
}
