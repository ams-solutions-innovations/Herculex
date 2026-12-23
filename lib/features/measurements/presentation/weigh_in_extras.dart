import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/application/weigh_in_providers.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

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

/// Asks the user for a picture (camera or gallery) and returns the picked
/// file's path, or null when nothing was picked.
typedef WeighInPhotoPicker = Future<String?> Function(BuildContext context);

/// The rows under the dial: "Weighed at" and, below it, the photo slots.
class WeighInExtras extends StatelessWidget {
  const WeighInExtras({
    super.key,
    required this.controller,
    required this.now,
    this.pickPhoto = pickWeighInPhoto,
    this.showPhotos = true,
  });

  /// False when an existing weigh-in is corrected: only its day and time.
  final bool showPhotos;

  final WeighInExtrasController controller;

  /// The app clock, read when the time is picked.
  final DateTime Function() now;

  /// Replaceable in tests; the real one opens the camera or the gallery.
  final WeighInPhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            _WeighedAtRow(controller: controller, now: now),
            if (showPhotos) const SizedBox(height: 4),
            if (showPhotos)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _PhotoSlot(
                      label: 'Scale',
                      path: controller.scalePhotoPath,
                      onPick: () async {
                        final picked = await pickPhoto(context);
                        if (picked != null) controller.scalePhotoPath = picked;
                      },
                      onRemove: () => controller.scalePhotoPath = null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PhotoSlot(
                      label: 'Body',
                      path: controller.bodyPhotoPath,
                      onPick: () async {
                        final picked = await pickPhoto(context);
                        if (picked != null) controller.bodyPhotoPath = picked;
                      },
                      onRemove: () => controller.bodyPhotoPath = null,
                      footer: controller.bodyPhotoPath == null
                          ? null
                          : _PoseChoice(controller: controller),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// "Weighed on" (the day) and "Weighed at" (the time): a weigh-in forgotten
/// yesterday, or last week, can still be logged.
class _WeighedAtRow extends StatelessWidget {
  const _WeighedAtRow({required this.controller, required this.now});

  final WeighInExtrasController controller;
  final DateTime Function() now;

  /// How far back a day can be picked.
  static const _maxDaysBack = 730;

  Future<void> _pickDay(BuildContext context) async {
    Haptics.selection();
    final current = controller.measuredAt;
    final today = now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(today.year, today.month, today.day - _maxDaysBack),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: 'Weighed on',
    );
    if (picked == null) return;
    controller.measuredAt = weighInOnDay(
      now: today,
      day: picked,
      hour: current.hour,
      minute: current.minute,
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    Haptics.selection();
    final current = controller.measuredAt;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null) return;
    final today = now();
    controller.measuredAt = _isSameDay(current, today)
        // Today, a time later than now was last night's.
        ? resolveWeighInTime(
            now: today,
            hour: picked.hour,
            minute: picked.minute,
          )
        : weighInOnDay(
            now: today,
            day: current,
            hour: picked.hour,
            minute: picked.minute,
          );
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dayText(DateTime at) {
    final today = now();
    if (_isSameDay(at, today)) return 'Today';
    if (_isSameDay(at, DateTime(today.year, today.month, today.day - 1))) {
      return 'Yesterday';
    }
    return DateFormat('EEE, d MMM').format(at);
  }

  @override
  Widget build(BuildContext context) {
    final at = controller.measuredAt;
    return Column(
      children: [
        _PickRow(
          icon: Icons.event_rounded,
          label: 'Weighed on',
          value: _dayText(at),
          onTap: () => _pickDay(context),
        ),
        _PickRow(
          icon: Icons.schedule_rounded,
          label: 'Weighed at',
          value: formatClockTime(context, at),
          onTap: () => _pickTime(context),
        ),
      ],
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 18, color: hx.secondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: hx.onSurfaceVariant),
              ),
            ),
            Text(
              value,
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

/// Camera or gallery, then the picked file's path. A refused permission is
/// explained with a way to Settings and reads as nothing picked.
Future<String?> pickWeighInPhoto(BuildContext context) async {
  Haptics.light();
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt_rounded),
            title: const Text('Camera'),
            onTap: () => Navigator.pop(sheet, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: const Text('Gallery'),
            onTap: () => Navigator.pop(sheet, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  final notices = AppNotice.of(context);
  final file = await pickOrExplain(
    notices,
    () => ImagePicker().pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    ),
  );
  return file?.path;
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({
    required this.label,
    required this.path,
    required this.onPick,
    required this.onRemove,
    this.footer,
  });

  final String label;
  final String? path;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final picked = path;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: hx.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        if (picked == null)
          OutlinedButton.icon(
            onPressed: onPick,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
              padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
              alignment: Alignment.center,
            ),
            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
            label: const Text('Add photo', textAlign: TextAlign.center),
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(picked),
                  width: 64,
                  height: 64,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 64,
                    height: 64,
                    color: hx.surfaceVariant,
                    child: Icon(
                      Icons.image_outlined,
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove $label photo',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: onRemove,
              ),
            ],
          ),
        ?footer,
      ],
    );
  }
}

class _PoseChoice extends StatelessWidget {
  const _PoseChoice({required this.controller});

  final WeighInExtrasController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: const [
          ButtonSegment(value: 'front', label: Text('Front')),
          ButtonSegment(value: 'side', label: Text('Side')),
          ButtonSegment(value: 'back', label: Text('Back')),
        ],
        selected: {controller.bodyPose},
        onSelectionChanged: (picked) => controller.bodyPose = picked.single,
      ),
    );
  }
}

/// A small photo icon on a bodyweight row that has a scale photo for its day;
/// it opens the photo full screen. Nothing for any other row.
class ScalePhotoButton extends ConsumerWidget {
  const ScalePhotoButton({super.key, required this.dateIso});

  final String dateIso;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stored = ref.watch(scalePhotoPathsProvider).valueOrNull?[dateIso];
    if (stored == null) return const SizedBox.shrink();
    return IconButton(
      icon: const Icon(Icons.photo_outlined, size: 20),
      color: context.hx.secondary,
      tooltip: 'Scale photo',
      onPressed: () => showDialog<void>(
        context: context,
        builder: (dialog) => Dialog.fullscreen(
          backgroundColor:
              // fixed-colour: full-screen photo viewer
              Colors.black,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  child: Image.file(
                    LocalPhotoStore.resolveSync(stored),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        // fixed-colour: full-screen photo viewer
                        color: Colors.white54,
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: 'Close',
                    icon: const Icon(
                      Icons.close_rounded,
                      // fixed-colour: full-screen photo viewer
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(dialog).pop(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
