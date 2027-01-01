import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_app/core/profile/member_profile.dart';
import 'package:pocket_app/core/validation/field_validators.dart';
import 'package:pocket_app/core/validation/input_formatters.dart';
import 'package:pocket_app/features/auth/domain/auth_models.dart';

String _type(List<TextInputFormatter> formatters, String next, [String old = '']) {
  TextEditingValue at(String text) => TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
  final before = at(old);
  return formatters
      .fold(at(next), (value, f) => f.formatEditUpdate(before, value))
      .text;
}

void _all(String? Function(String) rule, {List<String> ok = const [], List<String> bad = const []}) {
  for (final value in ok) {
    expect(rule(value), isNull, reason: 'should pass: "$value"');
  }
  for (final value in bad) {
    expect(rule(value), isNotNull, reason: 'should fail: "$value"');
  }
}

void main() {
  test('email', () {
    _all(
      emailError,
      ok: ['name@example.com', ' a.b+tag@mail.co.in ', "o'neil@x-y.org", 'demo@pocket.local'],
      bad: [
        '', ' ', 'a@b', 'name', '@x.com', 'a@.com', 'a b@x.com', 'a..b@x.com',
        '.a@x.com', 'a.@x.com', 'a@x.c', 'a@@x.com', 'a@-x.com', 'a@x.com,',
        '${'a' * 65}@x.com', '${'a' * 60}@${'b' * 60}.com',
      ],
    );
    expect(emailError('', required: false), isNull);
    expect(emailError('a@b', required: false), isNotNull);
    expect(_type(emailInputFormatters, 'a b@x.com '), 'ab@x.com');
  });

  test('phone', () {
    _all(loginPhoneError, ok: ['4561237891', '98765 43210'], bad: ['', '987654321', '98765432101']);
    _all(newPhoneError, ok: ['9876543210', '6000000000'], bad: ['4561237891', '0000000000', '5999999999', '98765']);
    expect(newPhoneError('9876543210', current: '+919876543210'), isNotNull);
    expect(newPhoneError('9876543211', current: '+919876543210'), isNull);

    const plain = [PhoneInputFormatter()];
    expect(_type(plain, '+91 98765 43210'), '9876543210');
    expect(_type(plain, '09876543210'), '9876543210');
    expect(_type(plain, '98765a432101'), '9876543210');
    expect(_type(const [PhoneInputFormatter(spaced: true)], '9876543210'), '98765 43210');
    final middle = const PhoneInputFormatter(spaced: true).formatEditUpdate(
      const TextEditingValue(text: '98765 4321'),
      const TextEditingValue(
        text: '987065 4321',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );
    expect((middle.text, middle.selection.end), ('98706 54321', 4));
  });

  test('otp', () {
    _all(otpError, ok: ['123456'], bad: ['', '12345', '1234567', '12a456']);
  });

  test('name', () {
    _all(
      nameError,
      ok: ['Rahul Sharma', "D'Souza", 'Dr. A-B', 'राहुल शर्मा', 'जी', '李明'],
      bad: ['', ' ', 'A', 'Rahul1', 'Rahul 😀', '..', 'a' * 81],
    );
    expect(_type(nameInputFormatters, 'Ra1hul😀, शर्मा'), 'Rahul शर्मा');
  });

  test('date of birth boundaries', () {
    final today = DateTime(2027, 1, 1, 10);
    String? at(String iso) => dobError(iso, today: today);
    _all(at, ok: ['2014-01-01', '1927-01-01', '2000-02-29'], bad: ['', 'abc', '2014-01-02', '1926-01-01', '2027-01-02']);
    expect(at('2027-01-02'), contains('future'));
    expect(latestBirthDate(today), DateTime(2014));
    final leap = DateTime(2028, 2, 29);
    expect(latestBirthDate(leap), DateTime(2015, 2, 28));
    expect(dobError('2015-02-28', today: leap), isNull);
    expect(dobError('2015-03-01', today: leap), isNotNull);
  });

  test('postal codes by country', () {
    void check(String country, {required List<String> ok, required List<String> bad}) =>
        _all((v) => postalError(v, country), ok: ok, bad: bad);
    check('India', ok: ['411005'], bad: ['', '011005', '41100', '4110055', 'abcdef']);
    for (final c in ['United States', 'Sri Lanka', 'Saudi Arabia', 'Nepal', 'Malaysia', 'Kuwait']) {
      check(c, ok: ['01234'], bad: ['', '1234', '123456']);
    }
    check('Singapore', ok: ['018956'], bad: ['', '18956']);
    check('Australia', ok: ['2000'], bad: ['', '20000']);
    check('Bangladesh', ok: ['1207'], bad: ['120']);
    check('Oman', ok: ['100'], bad: ['', '1000']);
    check('United Kingdom', ok: ['SW1A 1AA', 'm1 1ae', 'B338TH'], bad: ['', '12345', 'SW1A']);
    check('Canada', ok: ['K1A 0B6', 'k1a0b6'], bad: ['', 'K1A 0BB', '12345']);
    check('Qatar', ok: ['', '12345'], bad: ['x']);
    check('United Arab Emirates', ok: [''], bad: ['--']);
    check('Germany', ok: ['10115', 'AB-123'], bad: ['', '12', 'ABCDE', '12345678901']);
    expect(_type(postalInputFormatters('India'), '4110055', '411005'), '411005');
    expect(_type(postalInputFormatters('Canada'), 'K1A 0B6!'), 'K1A 0B6');
  });

  test('address reports each field and a line that would be cut', () {
    Map<AddressField, String> check({
      String house = '12, MG Road',
      String area = 'Shivajinagar',
      String state = 'Maharashtra',
      String city = 'Pune',
      String postal = '411005',
      int length = 60,
    }) =>
        addressErrors(
          house: house,
          area: area,
          country: 'India',
          state: state,
          city: city,
          postal: postal,
          joinedLength: length,
        );
    expect(check(), isEmpty);
    expect(
      check(house: ' ', area: '-', state: '', city: '123', postal: '').keys,
      [
        AddressField.house,
        AddressField.area,
        AddressField.state,
        AddressField.city,
        AddressField.postal,
      ],
    );
    expect(check(area: 'A, B').keys, [AddressField.area]);
    expect(check(length: 240), isEmpty);
    expect(check(length: 241).keys, [AddressField.house]);
  });

  test('saved addresses read back in every postal format', () {
    for (final (country, postal) in [
      ('India', '411005'),
      ('Oman', '100'),
      ('United Kingdom', 'SW1A 1AA'),
      ('Canada', 'K1A 0B6'),
      ('Australia', '2000'),
      ('Germany', 'AB-123'),
    ]) {
      final parsed = parseSavedAddress(
        city: joinAddressLine(
          buildingName: '12, High Street',
          area: 'Sector 5',
          city: 'Town',
          postalCode: postal,
          state: 'Region',
          country: country,
        ),
        country: country,
      );
      expect(
        (parsed.building, parsed.area, parsed.city, parsed.postalCode, parsed.state),
        ('12, High Street', 'Sector 5', 'Town', postal, 'Region'),
        reason: country,
      );
    }
    // No postal code: the state list finds the state.
    final dubai = parseSavedAddress(
      city: '5 Al Wasl Road, Jumeirah 1, Dubai City, Dubai, United Arab Emirates',
      country: 'United Arab Emirates',
      knownStates: const ['Dubai'],
    );
    expect(
      (dubai.building, dubai.area, dubai.city, dubai.postalCode, dubai.state),
      ('5 Al Wasl Road', 'Jumeirah 1', 'Dubai City', '', 'Dubai'),
    );
  });

  test('weight', () {
    _all(weightTextError, ok: ['20', '300', '70.5', '70,5'], bad: ['', '0', '19.9', '300.1', '.', 'abc']);
    _all((v) => weightTextError(v, unit: 'lb'), ok: ['44', '660'], bad: ['43.9', '660.1', '20']);
    expect(_type(weightInputFormatters, '70.55', '70.5'), '70.5');
    expect(_type(weightInputFormatters, '70,5', '70,'), '70.5');
    expect(_type(weightInputFormatters, '68.181', '68.1818'), '68.181');
    expect(formatOneDecimal(68.1818), '68.2');
    expect(formatOneDecimal(70), '70');
  });

  test('BMI shows a dash for anything missing or impossible', () {
    expect(bmiText(70, 170), '24.2');
    expect(bmiText(20, 100), '20.0');
    expect(bmiText(300, 250), '48.0');
    for (final (kg, cm) in <(double?, double?)>[
      (null, null),
      (null, 170),
      (70, null),
      (0, 0),
      (70, 0),
      (0, 170),
      (19, 170),
      (301, 170),
      (70, 79),
      (70, 251),
      (-70, 170),
      (double.nan, 170),
      (70, double.infinity),
    ]) {
      expect(bmiText(kg, cm), '–', reason: '$kg kg, $cm cm');
    }
    expect(parseNumber('NaN'), isNull);
    expect(parseNumber('null'), isNull);
  });

  test('kg and lb convert both ways', () {
    expect(convertWeightText('70', 'kg', 'lb'), '154');
    expect(convertWeightText('154', 'lb', 'kg'), '70');
    expect(convertWeightText('', 'kg', 'lb'), '');
    expect(convertWeightText('.', 'kg', 'lb'), '.');
    expect(convertWeightText('70.25', 'kg', 'kg'), '70.25');
    for (var tenths = 200; tenths <= 3000; tenths++) {
      final kg = formatOneDecimal(tenths / 10);
      final lb = convertWeightText(kg, 'kg', 'lb');
      expect(convertWeightText(lb, 'lb', 'kg'), kg);
      expect(weightTextError(lb, unit: 'lb'), isNull, reason: '$kg kg');
    }
  });

  test('profile gender and weight', () {
    String gender(Object? value) => memberGender({
      'member': {'gender': value},
    });
    expect(gender(null), '');
    expect(gender('unknown'), '');
    expect(gender('Male'), 'male');
    expect(gender('prefer_not_to_say'), 'prefer_not');
    expect(memberGender(null), '');
    expect(memberWeightKg({'weight_kg': '72.5'}), 72.5);
    for (final bad in <Object?>[null, 0, 'null', 5, 900]) {
      expect(memberWeightKg({'weight_kg': bad}), isNull, reason: '$bad');
    }
  });

  test('height', () {
    expect(heightCmError(80), isNull);
    expect(heightCmError(250), isNull);
    expect(heightCmError(79.9), isNotNull);
    expect(heightCmError(250.1), isNotNull);
    expect(heightCmError(0), 'Enter your height.');
    expect(feetInchesErrors('5', '11'), (feet: null, inches: null));
    expect(feetInchesErrors('5', ''), (feet: null, inches: null));
    expect(feetInchesErrors('5', '12').inches, isNotNull);
    expect(feetInchesErrors('', '5').feet, isNotNull);
    expect(feetInchesErrors('9', '0').feet, isNotNull);
    expect(feetInchesErrors('2', '8').feet, isNull);
    expect(feetInchesErrors('8', '2').feet, isNull);
    expect(feetInchesErrors('8', '3').feet, isNotNull);
    expect(cmFromFeetInchesText('5', '12'), 0);
  });

  test('workout sets', () {
    _all(repsError, ok: ['1', '999'], bad: ['', '0', '1000', '10-12']);
    expect(repsError('10-12', target: '10-12'), isNull);
    expect(repsError('', target: ''), isNotNull);
    expect(setWeightError(null), isNull);
    expect(setWeightError(0), isNull);
    expect(setWeightError(500), isNull);
    expect(setWeightError(500.5), isNotNull);
    final reps = [NumberInputFormatter(digits: 3)];
    expect(_type(reps, '1234', '123'), '123');
    expect(_type(reps, '10-1', '10-12'), '10-1');
    expect(_type(reps, '8', '10-12'), '8');
  });

  test('offer code and message', () {
    _all(offerCodeError, ok: ['POCKET10', 'a_b-1'], bad: ['', ' ', 'A B', 'A!', 'A' * 41]);
    expect(_type(offerInputFormatters, 'POCKET 10!'), 'POCKET10');
    _all(messageError, ok: ['Hi'], bad: ['', ' \n ']);
  });
}
