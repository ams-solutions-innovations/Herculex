import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/application/lighter_session.dart';
import 'package:herculex/features/programs/data/weekly_adaptation_repository.dart';
import 'package:herculex/features/programs/domain/recovery_adjustment.dart';

/// "Lighter session today?": every exercise that loses sets, before and after,
/// and one button that makes the change. It touches today's session only.
class LighterSessionSheet extends StatefulWidget {
  const LighterSessionSheet({
    super.key,
    required this.preview,
    required this.onConfirm,
  });

  final LighterSessionPreview preview;

  /// Writes the change. Throws if the plan moved on since it was previewed.
  final Future<void> Function() onConfirm;

  /// Resolves to true when the change was made.
  static Future<bool> show(
    BuildContext context, {
    required LighterSessionPreview preview,
    required Future<void> Function() onConfirm,
  }) async =>
      await HxSheet.show<bool>(
        context,
        builder: (_) =>
            LighterSessionSheet(preview: preview, onConfirm: onConfirm),
      ) ??
      false;

  @override
  State<LighterSessionSheet> createState() => _LighterSessionSheetState();
}

class _LighterSessionSheetState extends State<LighterSessionSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onConfirm();
      if (mounted) Navigator.of(context).pop(true);
    } on AdaptationStaleException catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } on Object {
      if (mounted) {
        setState(() => _error = 'Could not change today. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final preview = widget.preview;

    return HxSheet(
      title: 'Lighter session today?',
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: HxSpace.x2),
          Text(
            preview.reason,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: hx.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: HxSpace.x4),
          for (final change in preview.changes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(change.name, style: theme.textTheme.bodyLarge),
                  ),
                  Text(
                    '${change.before} → ${change.after}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Text('Whole session', style: theme.textTheme.bodyLarge),
              ),
              Text(
                '${setsLabel(preview.before)} → '
                '${setsLabel(preview.after)}',
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x3),
          Text(
            "Only today's session changes. Your program and templates stay "
            'as they are, and you can undo this.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: hx.onSurfaceVariant,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: HxSpace.x3),
            Text(_error!, style: TextStyle(color: hx.danger)),
          ],
          const SizedBox(height: HxSpace.x4),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _confirm,
              child: const Text("Apply to today's workout"),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
              child: const Text('Not now'),
            ),
          ),
        ],
      ),
    );
  }
}
