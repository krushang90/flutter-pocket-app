import 'package:flutter/services.dart';

import 'field_validators.dart';

/// 10 digits. A pasted `+91` or leading 0 is dropped. [spaced] shows
/// `98765 43210`.
class PhoneInputFormatter extends TextInputFormatter {
  const PhoneInputFormatter({this.spaced = false});

  final bool spaced;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = digitsOf(newValue.text);
    final end = newValue.selection.end;
    var caret = end < 0
        ? digits.length
        : digitsOf(newValue.text.substring(0, end)).length;
    final prefix = digits.length == 12 && digits.startsWith('91')
        ? 2
        : digits.length == 11 && digits.startsWith('0')
            ? 1
            : 0;
    digits = digits.substring(prefix);
    caret = (caret - prefix).clamp(0, digits.length);
    if (digits.length > 10) digits = digits.substring(0, 10);
    if (caret > digits.length) caret = digits.length;
    if (spaced && digits.length > 5) {
      digits = '${digits.substring(0, 5)} ${digits.substring(5)}';
      if (caret > 5) caret += 1;
    }
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: caret),
    );
  }
}

/// A number with a limited size. Edits that make the text shorter always pass,
/// so an older long value can still be corrected.
class NumberInputFormatter extends TextInputFormatter {
  NumberInputFormatter({required int digits, int decimals = 0})
      : _shape = RegExp(
          decimals == 0
              ? '^\\d{0,$digits}\$'
              : '^\\d{0,$digits}(\\.\\d{0,$decimals})?\$',
        );

  final RegExp _shape;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Some keyboards type a comma for the decimal point.
    final text = newValue.text.replaceAll(',', '.');
    if (_shape.hasMatch(text) || text.length < oldValue.text.length) {
      return newValue.copyWith(text: text);
    }
    return oldValue;
  }
}

final emailInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.deny(RegExp(r'\s')),
  LengthLimitingTextInputFormatter(maxEmailLength),
];

final nameInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(
    RegExp("[\\p{L}\\p{M}\u200c\u200d .'\u2019-]", unicode: true),
  ),
  LengthLimitingTextInputFormatter(maxNameLength),
];

final houseInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.singleLineFormatter,
  LengthLimitingTextInputFormatter(maxHouseLength),
];

/// Commas separate the parts of the saved address line.
final areaInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.singleLineFormatter,
  FilteringTextInputFormatter.deny(','),
  LengthLimitingTextInputFormatter(maxPlaceLength),
];

final offerInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9_-]')),
  LengthLimitingTextInputFormatter(40),
];

final weightInputFormatters = <TextInputFormatter>[
  NumberInputFormatter(digits: 3, decimals: 1),
];

final setWeightInputFormatters = <TextInputFormatter>[
  NumberInputFormatter(digits: 3, decimals: 2),
];

List<TextInputFormatter> postalInputFormatters(String country) {
  final digits = postalDigits(country);
  if (digits != null) return [NumberInputFormatter(digits: digits)];
  return [
    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9 -]')),
    LengthLimitingTextInputFormatter(maxPostalLength),
  ];
}
