import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// Drag to reorder the Sleep page's cards within their part of the page, and
/// switch off the ones not wanted.
class SleepLayoutSheet extends ConsumerWidget {
  const SleepLayoutSheet({super.key});

  static Future<void> show(BuildContext context) =>
      HxSheet.show<void>(context, builder: (_) => const SleepLayoutSheet());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final layout = ref.watch(sleepLayoutProvider);
    final controller = ref.read(sleepLayoutProvider.notifier);

    return HxSheet(
      title: 'Adjust cards',
      subtitle: 'Drag to reorder. Switch off what you do not need.',
      initialSize: 0.8,
      trailing: TextButton(
        onPressed: controller.reset,
        child: const Text('Reset'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final group in SleepCardGroup.values) ...[
            const SizedBox(height: 16),
            SleepSectionTitle(group.label.toUpperCase()),
            const SizedBox(height: 6),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: (oldIndex, newIndex) {
                Haptics.selection();
                controller.reorder(group, oldIndex, newIndex);
              },
              children: [
                for (final (index, slot) in layout.slotsOf(group).indexed)
                  Material(
                    key: ValueKey(slot.card),
                    type: MaterialType.transparency,
                    child: Row(
                      children: [
                        if (layout.slotsOf(group).length > 1)
                          ReorderableDragStartListener(
                            index: index,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Icon(
                                Icons.drag_handle,
                                color: hx.onSurfaceVariant,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            slot.card.label,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: slot.visible ? null : hx.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Switch(
                          value: slot.visible,
                          onChanged: (_) {
                            Haptics.selection();
                            controller.toggle(slot.card);
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
