import '../l10n/locale_controller.dart';

const _eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

/// Converts ASCII digits to Eastern Arabic (١٢٣) when the user prefers them.
/// Applied at display time only — stored and transmitted numbers are always ASCII.
String localizeDigits(String input, DigitStyle style) {
  if (style == DigitStyle.western) return input;
  final buffer = StringBuffer();
  for (final unit in input.codeUnits) {
    final digit = unit - 0x30;
    buffer.write(digit >= 0 && digit <= 9 ? _eastern[digit] : String.fromCharCode(unit));
  }
  return buffer.toString();
}
