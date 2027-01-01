import '../profile/height_units.dart';

/// Form rules for the whole app. Each function returns the message to show
/// under the field, or null when the value is fine.

const maxEmailLength = 120;
const maxNameLength = 80;
const maxHouseLength = 80;
const maxPlaceLength = 60;
const maxPostalLength = 10;
const maxAddressLineLength = 240;
const minMemberAge = 13;
const maxMemberAge = 100;
const minWeightKg = 20.0;
const maxWeightKg = 300.0;
const maxSetWeightKg = 500.0;
const maxMessageLength = 1000;

/// The app stores kg and has always used this factor.
const lbPerKg = 2.2;

final _email = RegExp(
  r"^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*"
  r'@([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,}$',
);
final _nameCharacters = RegExp(
  "^[\\p{L}\\p{M}\u200c\u200d .'\u2019-]+\$",
  unicode: true,
);
final _letterOrMark = RegExp(r'[\p{L}\p{M}]', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

String digitsOf(String raw) => raw.replaceAll(RegExp(r'\D'), '');

String? emailError(String raw, {bool required = true}) {
  final value = raw.trim();
  if (value.isEmpty) return required ? 'Enter your email.' : null;
  if (value.length > maxEmailLength ||
      value.indexOf('@') > 64 ||
      !_email.hasMatch(value)) {
    return 'Enter a valid email, like name@example.com.';
  }
  return null;
}

/// Sign-in accepts any 10 digits, because existing accounts must still open.
String? loginPhoneError(String raw) {
  final digits = digitsOf(raw);
  if (digits.isEmpty) return 'Enter your mobile number.';
  if (digits.length != 10) return 'Enter a 10-digit mobile number.';
  return null;
}

String? newPhoneError(String raw, {String current = ''}) {
  final basic = loginPhoneError(raw);
  if (basic != null) return basic;
  final digits = digitsOf(raw);
  if (!RegExp(r'^[6-9]').hasMatch(digits)) {
    return 'Mobile number must start with 6, 7, 8 or 9.';
  }
  final old = digitsOf(current);
  if (old.length >= 10 && old.substring(old.length - 10) == digits) {
    return 'This is already your mobile number.';
  }
  return null;
}

String? otpError(String raw) =>
    RegExp(r'^\d{6}$').hasMatch(raw.trim()) ? null : 'Enter the 6-digit OTP.';

String? nameError(String raw, {String label = 'your name'}) {
  final value = raw.trim();
  if (value.isEmpty) return 'Enter $label.';
  if (!_nameCharacters.hasMatch(value)) {
    return 'Use letters only, no numbers or symbols.';
  }
  if (_letterOrMark.allMatches(value).length < 2) {
    return 'Enter at least 2 letters.';
  }
  if (value.length > maxNameLength) {
    return 'Use up to $maxNameLength characters.';
  }
  return null;
}

int ageOn(DateTime birth, DateTime today) {
  final hadBirthday = today.month > birth.month ||
      (today.month == birth.month && today.day >= birth.day);
  return today.year - birth.year - (hadBirthday ? 0 : 1);
}

/// Last birth date that is old enough today.
DateTime latestBirthDate(DateTime today) {
  final date = DateTime(today.year - minMemberAge, today.month, today.day);
  // 29 February rolls into March when that year is not a leap year.
  return date.month == today.month ? date : DateTime(date.year, date.month, 0);
}

String? dobError(String iso, {DateTime? today}) {
  if (iso.trim().isEmpty) return 'Select your date of birth.';
  final birth = DateTime.tryParse(iso.trim());
  if (birth == null) return 'Select a valid date of birth.';
  final now = today ?? DateTime.now();
  if (birth.isAfter(now)) return "Date of birth can't be in the future.";
  final age = ageOn(birth, now);
  if (age < minMemberAge) {
    return 'You must be at least $minMemberAge years old.';
  }
  if (age > maxMemberAge) return 'Select a valid date of birth.';
  return null;
}

/// Countries where many addresses have no postal code.
bool postalCodeOptional(String country) =>
    const {'united arab emirates', 'qatar'}.contains(country.trim().toLowerCase());

/// Digits in the postal code, or null when letters are possible.
int? postalDigits(String country) => switch (country.trim().toLowerCase()) {
      '' || 'india' || 'singapore' => 6,
      'united states' ||
      'sri lanka' ||
      'saudi arabia' ||
      'nepal' ||
      'malaysia' ||
      'kuwait' =>
        5,
      'australia' || 'bangladesh' => 4,
      'oman' => 3,
      _ => null,
    };

bool isIndia(String country) =>
    const {'', 'india'}.contains(country.trim().toLowerCase());

String postalLabel(String country) =>
    isIndia(country) ? 'PIN code' : 'Postal code';

bool matchesPostalFormat(String value, String country) {
  final digits = postalDigits(country);
  if (digits != null) {
    return RegExp('^\\d{$digits}\$').hasMatch(value) &&
        !(isIndia(country) && value.startsWith('0'));
  }
  final upper = value.toUpperCase();
  return switch (country.trim().toLowerCase()) {
    'united kingdom' =>
      RegExp(r'^[A-Z]{1,2}\d[A-Z\d]? ?\d[A-Z]{2}$').hasMatch(upper),
    'canada' => RegExp(r'^[A-Z]\d[A-Z][ -]?\d[A-Z]\d$').hasMatch(upper),
    _ => RegExp(r'^(?=.*\d)[A-Z\d][A-Z\d -]{1,8}[A-Z\d]$').hasMatch(upper),
  };
}

String? postalError(String raw, String country) {
  final value = raw.trim();
  final label = postalLabel(country);
  if (value.isEmpty) {
    return postalCodeOptional(country) ? null : 'Enter your $label.';
  }
  if (matchesPostalFormat(value, country)) return null;
  final digits = postalDigits(country);
  if (isIndia(country) && value.length == digits && value.startsWith('0')) {
    return "PIN code can't start with 0.";
  }
  return digits == null
      ? 'Enter a valid $label.'
      : 'Enter a $digits-digit $label.';
}

enum AddressField { house, area, country, state, city, postal }

/// [joinedLength] is the length of the whole line that will be saved.
Map<AddressField, String> addressErrors({
  required String house,
  required String area,
  required String country,
  required String state,
  required String city,
  required String postal,
  required int joinedLength,
}) {
  String? text(String raw, String empty, int max) {
    final value = raw.trim();
    if (!_letterOrDigit.hasMatch(value)) return empty;
    if (value.length > max) return 'Use up to $max characters.';
    return null;
  }

  final areaError = text(area, 'Enter your area.', maxPlaceLength) ??
      (area.contains(',') ? 'Remove the comma from the area.' : null);
  final errors = <AddressField, String?>{
    AddressField.house:
        text(house, 'Enter your house / flat and street.', maxHouseLength),
    AddressField.area: areaError,
    AddressField.country: country.trim().isEmpty ? 'Select your country.' : null,
    AddressField.state: placeNameError(state, 'Select your state.'),
    AddressField.city: placeNameError(city, 'Select your city.'),
    AddressField.postal: postalError(postal, country),
  };
  final found = {
    for (final entry in errors.entries)
      if (entry.value != null) entry.key: entry.value!,
  };
  if (found.isEmpty && joinedLength > maxAddressLineLength) {
    found[AddressField.house] =
        'The full address is too long. Shorten the house or area.';
  }
  return found;
}

/// State and city names can be typed, so they need at least one letter.
String? placeNameError(String raw, String empty) {
  final value = raw.trim();
  if (!_letter.hasMatch(value)) return empty;
  if (value.length > maxPlaceLength) {
    return 'Use up to $maxPlaceLength characters.';
  }
  return null;
}

double? parseNumber(String raw) {
  final value = double.tryParse(raw.trim().replaceAll(',', '.'));
  return value != null && value.isFinite ? value : null;
}

double weightToKg(double value, String unit) =>
    unit == 'lb' ? value / lbPerKg : value;

double weightFromKg(double kg, String unit) =>
    unit == 'lb' ? kg * lbPerKg : kg;

/// The typed weight in another unit. Text that is not a number stays as it is.
String convertWeightText(String text, String from, String to) {
  final value = parseNumber(text);
  if (value == null || from == to) return text;
  return formatOneDecimal(weightFromKg(weightToKg(value, from), to));
}

/// At most one decimal, without a trailing ".0".
String formatOneDecimal(num value) {
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

String? weightError(double? value, {String unit = 'kg'}) {
  if (value == null || value == 0) return 'Enter your weight.';
  final kg = weightToKg(value, unit);
  // A tiny margin, so 44 lb is not refused by rounding.
  if (kg < minWeightKg - 0.001 || kg > maxWeightKg + 0.001) {
    final factor = unit == 'lb' ? lbPerKg : 1;
    return 'Enter a weight from ${(minWeightKg * factor).round()} '
        'to ${(maxWeightKg * factor).round()} $unit.';
  }
  return null;
}

String? weightTextError(String raw, {String unit = 'kg'}) =>
    weightError(parseNumber(raw), unit: unit);

String? heightCmError(double cm) {
  if (cm <= 0) return 'Enter your height.';
  return isValidHeightCm(cm)
      ? null
      : 'Enter a height from ${minHeightCm.round()} to ${maxHeightCm.round()} cm.';
}

/// BMI with one decimal, or a dash when either value is missing or impossible.
String bmiText(double? kg, double? cm) {
  if (kg == null || cm == null || !kg.isFinite || !cm.isFinite) return '–';
  if (weightError(kg) != null || heightCmError(cm) != null) return '–';
  final metres = cm / 100;
  return (kg / (metres * metres)).toStringAsFixed(1);
}

/// Null inches count as 0. Returns 0 when the pair is not a real height.
double cmFromFeetInchesText(String feet, String inches) {
  final ft = int.tryParse(feet.trim());
  final inch = inches.trim().isEmpty ? 0 : int.tryParse(inches.trim());
  if (ft == null || inch == null || inch > 11) return 0;
  return cmFromFeetInches(ft.toDouble(), inch.toDouble());
}

({String? feet, String? inches}) feetInchesErrors(String feet, String inches) {
  final inch = inches.trim().isEmpty ? 0 : int.tryParse(inches.trim());
  final inchError = inch == null || inch > 11 ? 'Use 0 to 11.' : null;
  if (int.tryParse(feet.trim()) == null) {
    return (feet: 'Enter feet.', inches: inchError);
  }
  if (inchError != null) return (feet: null, inches: inchError);
  return isValidHeightCm(cmFromFeetInchesText(feet, inches))
      ? (feet: null, inches: null)
      : (feet: 'Use 2 ft 8 in to 8 ft 2 in.', inches: null);
}

/// [target] is what the plan filled in, for example `10-12`. It stays valid
/// until the member changes it.
String? repsError(String raw, {String target = ''}) {
  final value = raw.trim();
  if (value.isNotEmpty && value == target.trim()) return null;
  final reps = int.tryParse(value);
  return reps != null && reps >= 1 && reps <= 999
      ? null
      : 'Enter reps from 1 to 999.';
}

String? setWeightError(double? kg) =>
    kg == null || (kg >= 0 && kg <= maxSetWeightKg)
        ? null
        : 'Enter a weight up to ${maxSetWeightKg.round()} kg.';

String? offerCodeError(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return 'Enter an offer code.';
  return RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(value)
      ? null
      : 'Use letters, numbers, - and _ only.';
}

String? messageError(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return 'Enter your message.';
  return value.length > maxMessageLength
      ? 'Use up to $maxMessageLength characters.'
      : null;
}
