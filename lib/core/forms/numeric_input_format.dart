import 'package:flutter/services.dart';

class NumericInputFormat extends TextInputFormatter {
  const NumericInputFormat({
    this.integerDigits,
    this.decimalDigits,
    this.decimal = false,
    this.signed = false,
  });

  final int? integerDigits;
  final int? decimalDigits;
  final bool decimal;
  final bool signed;

  TextInputType get keyboard =>
      TextInputType.numberWithOptions(decimal: decimal, signed: signed);

  static final _wholeDigits = RegExp(r'^[0-9]+$');
  static final _groupedDigits = RegExp(r'^[0-9]{1,3}(,[0-9]{3})+$');
  static final _unfinishedGroup = RegExp(
    r'^[0-9]{1,3}(,[0-9]{3})*,[0-9]{0,2}$',
  );
  static final _fractionDigits = RegExp(r'^[0-9]*$');

  bool _matches(String raw, {required bool editing}) {
    final unsigned = signed && (raw.startsWith('-') || raw.startsWith('+'))
        ? raw.substring(1)
        : raw;
    if (unsigned.isEmpty) return editing;

    final parts = unsigned.split('.');
    final whole = parts.first;
    final hasFraction = parts.length == 2;
    if (parts.length > 2 || (hasFraction && !decimal)) return false;
    final validWhole =
        _wholeDigits.stringMatch(whole) == whole ||
        _groupedDigits.stringMatch(whole) == whole ||
        (editing &&
            !hasFraction &&
            _unfinishedGroup.stringMatch(whole) == whole);
    if (!validWhole ||
        (integerDigits != null &&
            whole.replaceAll(',', '').length > integerDigits!)) {
      return false;
    }
    if (!hasFraction) return true;

    final fraction = parts.last;
    return (editing || fraction.isNotEmpty) &&
        _fractionDigits.stringMatch(fraction) == fraction &&
        (decimalDigits == null || fraction.length <= decimalDigits!);
  }

  num? parse(String raw) {
    final value = raw.trim();
    if (!_matches(value, editing: false)) return null;
    final normalized = value.replaceAll(',', '');
    final number = decimal
        ? num.tryParse(normalized)
        : int.tryParse(normalized);
    return number != null && number.isFinite ? number : null;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    return _matches(newValue.text, editing: true) ? newValue : oldValue;
  }
}
