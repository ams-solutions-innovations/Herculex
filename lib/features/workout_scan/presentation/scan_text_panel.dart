import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_living_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';

/// Step one for text: paste a workout. [error] is why the last reading
/// failed; the text stays so the user can fix it.
class ScanTextPanel extends ConsumerStatefulWidget {
  const ScanTextPanel({
    super.key,
    this.initialText = '',
    this.error,
    this.window,
  });

  final String initialText;
  final String? error;

  /// The workout the text is meant to fill.
  final ScanWindow? window;

  @override
  ConsumerState<ScanTextPanel> createState() => _ScanTextPanelState();
}

class _ScanTextPanelState extends ConsumerState<ScanTextPanel> {
  late final _text = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// The clipboard is read only here, on the user's tap.
  Future<void> _paste() async {
    final notices = AppNotice.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final pasted = data?.text ?? '';
    if (pasted.trim().isEmpty) {
      notices.show('There is no text to paste.');
      return;
    }
    setState(() => _text.text = pasted);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context.hxLook.showsDoodles) ...[
          const Center(child: HxLivingDoodle(HxDoodleId.notebook, size: 112)),
          const SizedBox(height: HxSpace.x2),
        ],
        Text(
          'A workout you copied from Hevy or were sent. Hevy text is read on '
          'your phone; anything else is read by Herculex AI. You check it '
          'before anything is saved.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: HxSpace.x4),
        HxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('scan-text'),
                controller: _text,
                minLines: 8,
                maxLines: 14,
                maxLength: maxScanTextLength,
                // Cutting a paste short would lose sets without a word.
                maxLengthEnforcement: MaxLengthEnforcement.none,
                decoration: const InputDecoration(
                  hintText: 'Bench Press\nSet 1: 80 kg x 5',
                  alignLabelWithHint: true,
                  labelText: 'Workout text',
                ),
              ),
              const SizedBox(height: HxSpace.x2),
              OutlinedButton.icon(
                key: const ValueKey('scan-paste'),
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste'),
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
        ValueListenableBuilder(
          valueListenable: _text,
          builder: (context, value, _) {
            final length = value.text.length;
            final readable =
                value.text.trim().isNotEmpty && length <= maxScanTextLength;
            return FilledButton(
              key: const ValueKey('scan-read-text'),
              onPressed: readable
                  ? () => ref
                        .read(workoutScanControllerProvider.notifier)
                        .readText(value.text, window: widget.window)
                  : null,
              child: const Text('Read workout'),
            );
          },
        ),
      ],
    );
  }
}
