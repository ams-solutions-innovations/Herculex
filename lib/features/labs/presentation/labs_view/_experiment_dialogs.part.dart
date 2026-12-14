part of '../labs_view.dart';

// Stopping, reading and starting an experiment.

Future<void> _confirmStop(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> experiment,
) async {
  final stop = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Stop this experiment?'),
      content: const Text(
        'It moves to past experiments without a conclusion. Your logs are '
        'unaffected.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Keep running'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Stop experiment'),
        ),
      ],
    ),
  );
  if (stop != true) return;
  await ref
      .read(labsRepositoryProvider)
      .stopExperiment(experiment, at: ref.read(clockProvider).now());
}

/// The full protocol and the comparison so far.
Future<void> _showExperimentDetails(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> e,
) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: Text(e['title']),
    content: SingleChildScrollView(
      child: Text(
        'Usual setup: ${e['baselineDescription'] ?? 'Usual routine'}\nPlanned change: ${e['changeDescription'] ?? e['change']}\n\n${e['protocol']}\n\n${_experimentText(e)}\n\nUsual days end ${e['baselineEnd'].toString().substring(0, 10)}\nReview ${e['end'].toString().substring(0, 10)}\n\nLog anything that differed on the change timeline.',
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
    ],
  ),
);

/// [template] preselects what to change; null makes the user choose.
Future<void> _startExperiment(
  BuildContext context,
  WidgetRef ref, {
  String? template,
}) => showDialog<void>(
  context: context,
  builder: (_) => _NewExperimentDialog(template: template, notify: context),
);

/// Owns the text fields, so they live until the closing dialog is gone.
class _NewExperimentDialog extends ConsumerStatefulWidget {
  const _NewExperimentDialog({required this.template, required this.notify});

  final String? template;

  /// The screen behind: notices show there, not in the dialog.
  final BuildContext notify;

  @override
  ConsumerState<_NewExperimentDialog> createState() =>
      _NewExperimentDialogState();
}

class _NewExperimentDialogState extends ConsumerState<_NewExperimentDialog> {
  late String? _selected = widget.template;
  late final _target = TextEditingController(text: _suggested(_selected));
  final _baseline = TextEditingController();
  final _change = TextEditingController();

  static String _suggested(String? id) {
    final target = labsExperimentTemplates[id]?.target;
    if (target == null) return '';
    return target == target.roundToDouble()
        ? target.toStringAsFixed(0)
        : '$target';
  }

  @override
  void dispose() {
    _target.dispose();
    _baseline.dispose();
    _change.dispose();
    super.dispose();
  }

  void _select(String? id) => setState(() {
    // A target the user typed survives a change of mind.
    if (_target.text == _suggested(_selected)) _target.text = _suggested(id);
    _selected = id;
  });

  Future<void> _start() async {
    try {
      final id = _selected;
      if (id == null) {
        throw StateError('Choose what you will change first.');
      }
      if (_baseline.text.trim().isEmpty || _change.text.trim().isEmpty) {
        throw StateError(
          'Describe your usual setup and the single planned change first.',
        );
      }
      await ref
          .read(labsRepositoryProvider)
          .startExperiment(
            id,
            ref.read(clockProvider).now(),
            // Decimal keypads in much of Europe type a comma.
            double.tryParse(_target.text.replaceAll(',', '.')) ?? 0,
            baselineDescription: _baseline.text.trim(),
            changeDescription: _change.text.trim(),
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (widget.notify.mounted) {
        AppNotice.show(
          widget.notify,
          e is StateError ? e.message : 'Enter a positive target change.',
          kind: AppNoticeKind.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final chosen = labsExperimentTemplates[_selected];
    return AlertDialog(
      title: const Text('One change at a time'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _selected,
              isExpanded: true,
              hint: const Text('What will you change?'),
              items: [
                for (final t in labsExperimentTemplates.entries)
                  DropdownMenuItem(value: t.key, child: Text(t.value.title)),
              ],
              onChanged: _select,
            ),
            const SizedBox(height: 12),
            Text(
              '14 days of your usual routine, then 14 days changing one '
              'factor. This is a descriptive comparison, not a blinded '
              'trial.${chosen == null ? '' : ' ${chosen.record}'}',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _baseline,
              decoration: InputDecoration(
                labelText: 'Your usual setup',
                hintText: chosen?.baselineHint,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _change,
              decoration: InputDecoration(
                labelText: 'The single planned change',
                hintText: chosen?.changeHint,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: chosen == null
                    ? 'Meaningful change'
                    : 'Meaningful change (${chosen.unit})',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _start, child: const Text('Start experiment')),
      ],
    );
  }
}
