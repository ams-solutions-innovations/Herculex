import 'package:flutter/material.dart';

import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';

/// Modal sheet allowing the user to pick a preset workout/program emoji or
/// enter any custom emoji from their keyboard.
class WorkoutIconPickerSheet extends StatefulWidget {
  final String currentIcon;
  final String title;
  final String? subtitle;

  const WorkoutIconPickerSheet({
    super.key,
    required this.currentIcon,
    this.title = 'Choose Icon',
    this.subtitle,
  });

  static Future<String?> show(
    BuildContext context, {
    required String currentIcon,
    String title = 'Choose Icon',
    String? subtitle,
  }) {
    return HxSheet.show<String>(
      context,
      builder: (_) => WorkoutIconPickerSheet(
        currentIcon: currentIcon,
        title: title,
        subtitle: subtitle,
      ),
    );
  }

  @override
  State<WorkoutIconPickerSheet> createState() => _WorkoutIconPickerSheetState();
}

class _WorkoutIconPickerSheetState extends State<WorkoutIconPickerSheet> {
  late final TextEditingController _customController;
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected =
        WorkoutIconGenerator.normalizeIcon(widget.currentIcon) ??
        WorkoutIconGenerator.defaultWorkoutIcon;
    _customController = TextEditingController();
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _selectAndClose(String icon) {
    final normalized = WorkoutIconGenerator.normalizeIcon(icon);
    if (normalized == null) return;
    Haptics.selection();
    Navigator.of(context).pop(normalized);
  }

  void _submitCustom() {
    final normalized = WorkoutIconGenerator.normalizeIcon(
      _customController.text,
    );
    if (normalized == null) return;
    final firstCluster = normalized.characters.first;
    _selectAndClose(firstCluster);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: HxSheet(
        title: widget.title,
        subtitle:
            widget.subtitle ??
            'Pick an icon or enter any custom emoji from your keyboard.',
        scrollable: true,
        initialSize: 0.65,
        maxSize: 0.9,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(
                      alpha: 0.48,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(_selected, style: const TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _customController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submitCustom(),
                    onChanged: (value) {
                      final trimmed = WorkoutIconGenerator.normalizeIcon(value);
                      if (trimmed != null) {
                        setState(() => _selected = trimmed.characters.first);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Custom emoji',
                      hintText: 'Type or paste any emoji',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed:
                      WorkoutIconGenerator.normalizeIcon(
                            _customController.text,
                          ) !=
                          null
                      ? _submitCustom
                      : null,
                  child: const Text('Use'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.05,
              ),
              itemCount: WorkoutIconGenerator.choices.length,
              itemBuilder: (context, index) {
                final choice = WorkoutIconGenerator.choices[index];
                final isSelected = choice.emoji == _selected;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _selectAndClose(choice.emoji),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? theme.colorScheme.primary.withValues(alpha: 0.14)
                          : theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          choice.emoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          choice.label.split('/').first.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
