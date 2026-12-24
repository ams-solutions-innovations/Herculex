import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_service.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';

/// Step one: choose the screenshots. [error] is why the last reading failed;
/// the images stay so the user can try again.
class ScanPhotosPanel extends ConsumerStatefulWidget {
  const ScanPhotosPanel({super.key, required this.images, this.error});

  final List<XFile> images;
  final String? error;

  @override
  ConsumerState<ScanPhotosPanel> createState() => _ScanPhotosPanelState();
}

class _ScanPhotosPanelState extends ConsumerState<ScanPhotosPanel> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final notices = AppNotice.of(context);
    final controller = ref.read(workoutScanControllerProvider.notifier);
    final room = maxScanPhotos - widget.images.length;
    if (room <= 0) return;
    final picked = await pickOrExplain<List<XFile>>(
      notices,
      // pickMultiImage needs a limit of at least two.
      () => room == 1
          ? ImagePicker()
                .pickImage(
                  source: ImageSource.gallery,
                  maxWidth: _maxWidth,
                  imageQuality: _quality,
                )
                .then((f) => f == null ? <XFile>[] : [f])
          : ImagePicker().pickMultiImage(
              maxWidth: _maxWidth,
              imageQuality: _quality,
              limit: room,
            ),
      ifRefused: const <XFile>[],
    );
    if (picked == null || picked.isEmpty) return;
    controller.addImages(picked);
    if (picked.length > room) {
      notices.show('Only $maxScanPhotos images fit in one reading.');
    }
  }

  // Screenshots are text: wider than a food photo so small digits survive.
  static const _maxWidth = 1600.0;
  static const _quality = 85;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = ref.read(workoutScanControllerProvider.notifier);
    final images = widget.images;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Screenshots of a routine from Hevy, Instagram or a plan you were '
          'sent. Herculex AI reads the exercises, sets and reps. You check '
          'them before anything is saved.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: HxSpace.x4),
        HxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (images.isNotEmpty) ...[
                SizedBox(
                  height: 140,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: images.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: HxSpace.x2),
                    itemBuilder: (_, i) => _Thumb(
                      key: ValueKey('scan-photo-$i'),
                      image: images[i],
                      onRemove: () => controller.removeImage(i),
                    ),
                  ),
                ),
                const SizedBox(height: HxSpace.x3),
              ],
              OutlinedButton.icon(
                key: const ValueKey('scan-pick'),
                onPressed: images.length >= maxScanPhotos ? null : _pick,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(
                  images.isEmpty
                      ? 'Choose screenshots'
                      : images.length >= maxScanPhotos
                      ? 'Most you can add: $maxScanPhotos'
                      : 'Add more (${images.length} of $maxScanPhotos)',
                ),
              ),
              const SizedBox(height: HxSpace.x3),
              TextField(
                controller: _note,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Note for the AI (optional)',
                  hintText: 'e.g. weights are in lb',
                ),
              ),
            ],
          ),
        ),
        if (widget.error case final error?) ...[
          const SizedBox(height: HxSpace.x3),
          Text(
            error,
            key: const ValueKey('scan-error'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: HxSpace.x4),
        FilledButton(
          key: const ValueKey('scan-read'),
          onPressed: images.isEmpty
              ? null
              : () => controller.read(note: _note.text),
          child: Text(widget.error == null ? 'Read workout' : 'Try again'),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({super.key, required this.image, required this.onRemove});

  final XFile image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 0.62,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(HxRadius.sm),
        child: Stack(
          fit: StackFit.expand,
          children: [
            FutureBuilder<Uint8List>(
              future: image.readAsBytes(),
              builder: (_, snapshot) => snapshot.hasData
                  ? Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                      cacheWidth: 360,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: context.hxSwap(
                          Colors.black12,
                          (hx) => hx.surfaceVariant,
                        ),
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    )
                  : ColoredBox(
                      color: context.hxSwap(
                        Colors.black12,
                        (hx) => hx.surfaceVariant,
                      ),
                    ),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: IconButton.filledTonal(
                tooltip: 'Remove image',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 16),
                onPressed: onRemove,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
