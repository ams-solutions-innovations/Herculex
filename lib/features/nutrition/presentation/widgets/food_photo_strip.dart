import 'dart:io';

import 'package:flutter/material.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/nutrition/domain/food_photo_merge.dart';

/// The photos of one meal, side by side, with a tile to add another until
/// [maxFoodPhotos] are in. A photo can be removed while others remain.
class FoodPhotoStrip extends StatelessWidget {
  const FoodPhotoStrip({
    super.key,
    required this.photos,
    required this.onAdd,
    required this.onRemove,
    this.editable = true,
    this.canRemoveLast = false,
  });

  final List<File> photos;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  /// False while an analysis runs, so the photos cannot change under it.
  final bool editable;

  /// True where a photo is optional, so even the only one can be removed.
  final bool canRemoveLast;

  static const _height = 150.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canAdd = editable && canAddFoodPhoto(photos.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: _height,
          child: Row(
            children: [
              for (var i = 0; i < photos.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _Thumb(
                    key: ValueKey('food-photo-$i'),
                    file: photos[i],
                    onRemove: editable && (canRemoveLast || photos.length > 1)
                        ? () => onRemove(i)
                        : null,
                  ),
                ),
              ],
              if (canAdd) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    key: const ValueKey('food-photo-add'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: onAdd,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo_outlined),
                          SizedBox(height: 4),
                          Text('Add photo'),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (photos.length == 1 && canAdd) ...[
          const SizedBox(height: 6),
          Text(
            'Up to $maxFoodPhotos photos: the label, the nutrition table and '
            'the plate read better together.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({super.key, required this.file, this.onRemove});

  final File file;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image(
            image: FileImage(file),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                ColoredBox(color: AppColors.surfaceContainer),
          ),
          if (onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: IconButton.filledTonal(
                tooltip: 'Remove photo',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 16),
                onPressed: onRemove,
              ),
            ),
        ],
      ),
    );
  }
}
