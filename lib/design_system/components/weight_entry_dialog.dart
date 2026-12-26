import 'package:flutter/material.dart';
import 'package:herculex/core/utils/decimal_input.dart';
import 'package:herculex/core/utils/units.dart';

/// What the member did in [WeightEntryDialog]: a weight, or [kg] null when
/// they took the stored one away.
typedef WeightEntry = ({double? kg});

/// Asks for one weight, typed in the member's own unit. Returns null when it
/// was closed without a choice.
class WeightEntryDialog extends StatefulWidget {
  const WeightEntryDialog({
    super.key,
    required this.title,
    required this.format,
    this.message,
    this.initialKg,
    this.removeLabel,
  });

  final String title;
  final String? message;
  final WeightFormat format;
  final double? initialKg;

  /// Adds a button that takes the stored weight away.
  final String? removeLabel;

  static Future<WeightEntry?> show(
    BuildContext context, {
    required String title,
    required WeightFormat format,
    String? message,
    double? initialKg,
    String? removeLabel,
  }) => showDialog<WeightEntry>(
    context: context,
    builder: (_) => WeightEntryDialog(
      title: title,
      format: format,
      message: message,
      initialKg: initialKg,
      removeLabel: removeLabel,
    ),
  );

  @override
  State<WeightEntryDialog> createState() => _WeightEntryDialogState();
}

class _WeightEntryDialogState extends State<WeightEntryDialog> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    final kg = widget.initialKg;
    final value = kg == null ? '' : widget.format.formatValue(kg);
    _text = TextEditingController.fromValue(
      TextEditingValue(
        text: value,
        // Typing replaces the old weight.
        selection: TextSelection(baseOffset: 0, extentOffset: value.length),
      ),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  double? get _kg {
    final value = parseDecimal(_text.text);
    return value == null || value <= 0 ? null : widget.format.toKg(value);
  }

  void _save() {
    final kg = _kg;
    if (kg != null) Navigator.of(context).pop((kg: kg));
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final removeLabel = widget.removeLabel;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[Text(message), const SizedBox(height: 16)],
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: const [DecimalInputFormatter()],
              decoration: InputDecoration(suffixText: widget.format.suffix),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        if (removeLabel != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop((kg: null)),
            child: Text(removeLabel),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ValueListenableBuilder(
          valueListenable: _text,
          builder: (_, _, _) => FilledButton(
            onPressed: _kg == null ? null : _save,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }
}
