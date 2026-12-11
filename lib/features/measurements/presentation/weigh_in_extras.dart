import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';

/// What the weight sheet collects besides the weight: when it was taken (and,
/// from the photo slots, up to two pictures). Kept out of the sheet so that
/// file stays small.
class WeighInExtrasController extends ChangeNotifier {
  WeighInExtrasController(this._measuredAt);

  DateTime _measuredAt;
  String? _scalePhotoPath;
  String? _bodyPhotoPath;
  String _bodyPose = 'front';

  DateTime get measuredAt => _measuredAt;
  String? get scalePhotoPath => _scalePhotoPath;
  String? get bodyPhotoPath => _bodyPhotoPath;
  String get bodyPose => _bodyPose;

  set measuredAt(DateTime value) {
    _measuredAt = value;
    notifyListeners();
  }

  set scalePhotoPath(String? value) {
    _scalePhotoPath = value;
    notifyListeners();
  }

  set bodyPhotoPath(String? value) {
    _bodyPhotoPath = value;
    notifyListeners();
  }

  set bodyPose(String value) {
    _bodyPose = value;
    notifyListeners();
  }

  WeighInInput toInput(double kg) => WeighInInput(
    kg: kg,
    measuredAt: _measuredAt,
    scalePhotoPath: _scalePhotoPath,
    bodyPhotoPath: _bodyPhotoPath,
    bodyPose: _bodyPose,
  );
}

/// The rows under the dial: "Weighed at" and, below it, the photo slots.
class WeighInExtras extends StatelessWidget {
  const WeighInExtras({super.key, required this.controller, required this.now});

  final WeighInExtrasController controller;

  /// The app clock, read when the time is picked.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [_WeighedAtRow(controller: controller, now: now)],
        ),
      ),
    );
  }
}

class _WeighedAtRow extends StatelessWidget {
  const _WeighedAtRow({required this.controller, required this.now});

  final WeighInExtrasController controller;
  final DateTime Function() now;

  Future<void> _pick(BuildContext context) async {
    Haptics.selection();
    final current = controller.measuredAt;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null) return;
    controller.measuredAt = resolveWeighInTime(
      now: now(),
      hour: picked.hour,
      minute: picked.minute,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final at = controller.measuredAt;
    final today = now();
    final isToday =
        at.year == today.year && at.month == today.month && at.day == today.day;
    final time = formatClockTime(context, at);
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, size: 18, color: hx.secondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Weighed at',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: hx.onSurfaceVariant),
              ),
            ),
            Text(
              isToday ? time : 'Yesterday, $time',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: hx.secondary),
          ],
        ),
      ),
    );
  }
}
