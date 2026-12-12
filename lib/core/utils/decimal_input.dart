import 'package:flutter/services.dart';

/// The number typed in [text], with `,` or `.` as the decimal separator.
/// Null for anything else, a second separator included.
double? parseDecimal(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// For a field that takes a decimal number: digits and one separator, shown
/// as `.` whichever of the two was typed.
class DecimalInputFormatter extends TextInputFormatter {
  const DecimalInputFormatter();

  static final _typed = RegExp(r'^\d*\.?\d*$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text.replaceAll(',', '.');
    // Same length, so the cursor stays where it was.
    return _typed.hasMatch(text) ? newValue.copyWith(text: text) : oldValue;
  }
}
