import '../../../core/validation/field_validators.dart';

class AuthUser {
  const AuthUser({
    required this.id,
    this.fullName,
    this.email,
    this.phone,
    this.role,
  });

  final String id;
  final String? fullName;
  final String? email;
  final String? phone;
  final String? role;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: '${json['id'] ?? ''}',
      fullName: (json['display_name'] ?? json['full_name'] ?? json['name'])
          as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      role: json['role'] as String?,
    );
  }

  AuthUser copyWith({String? fullName}) {
    return AuthUser(
      id: id,
      fullName: fullName ?? this.fullName,
      email: email,
      phone: phone,
      role: role,
    );
  }
}

class OtpRequestResult {
  const OtpRequestResult({
    required this.phone,
    this.debugOtp,
    this.message,
    this.accountExists = false,
  });

  final String phone;
  final String? debugOtp;
  final String? message;
  final bool accountExists;
}

class OtpVerifyResult {
  const OtpVerifyResult({
    required this.token,
    required this.user,
    this.needsSignup = false,
    this.signupToken,
    this.entitlements,
    this.needsMembership = false,
    this.needsPathChoice = false,
  });

  final String token;
  final AuthUser user;
  final bool needsSignup;
  final String? signupToken;
  final Map<String, dynamic>? entitlements;
  final bool needsMembership;
  final bool needsPathChoice;
}

class MemberEntitlements {
  const MemberEntitlements({
    this.hasActiveHomeSubscription = false,
    this.raw = const {},
  });

  final bool hasActiveHomeSubscription;
  final Map<String, dynamic> raw;

  factory MemberEntitlements.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const MemberEntitlements();
    }
    final home = json['home_subscription'] ?? json['home_gym_subscription'];
    final activeFlag = json['has_active_home_subscription'] == true ||
        json['has_active_home_gym_subscription'] == true;
    final nestedActive = home is Map &&
        (home['is_active'] == true || home['active'] == true);
    return MemberEntitlements(
      hasActiveHomeSubscription: activeFlag || nestedActive,
      raw: Map<String, dynamic>.from(json),
    );
  }
}

/// PDF signup flow: Welcome → OTP → S02–S16 → plan ready → home.
enum AuthStatus {
  booting,
  unauthenticated,
  awaitingOtp,
  needsSignup,
  needsPlanGeneration,
  authenticated,
}

class HomeOnboardingPayload {
  const HomeOnboardingPayload({
    required this.fullName,
    required this.heightCm,
    required this.weightKg,
    required this.goal,
    required this.experience,
    required this.gender,
    this.sessionMinutes = 45,
    this.injuries = const <String>[],
    this.medicalProblems = const <String>[],
    this.medicalConsent = true,
    this.area = '',
    this.city = '',
    this.postalCode = '',
    this.blockNo = '',
    this.buildingName = '',
    this.state = '',
    this.country = 'India',
    this.email = '',
    this.dateOfBirth = '',
    this.trainPlace = 'gym',
  });

  final String fullName;
  final double heightCm;
  final double weightKg;
  final String goal;
  final String experience;
  final String gender;
  final int sessionMinutes;
  final List<String> injuries;
  final List<String> medicalProblems;
  final bool medicalConsent;
  final String area;
  final String city;
  final String postalCode;
  final String blockNo;
  final String buildingName;
  final String state;
  final String country;
  final String email;
  final String dateOfBirth;
  final String trainPlace;

  Map<String, dynamic> toApiJson() => {
        'full_name': fullName,
        'display_name': fullName,
        'email': email,
        'date_of_birth': dateOfBirth,
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'goal': goal,
        'goals': [goal],
        'experience': experience,
        'experience_level': experience,
        'experience_start_days': experience.toLowerCase().contains('adv')
            ? 391
            : experience.toLowerCase().contains('inter')
                ? 65
                : 0,
        'platform_consent_version': '2026-12-28',
        'gender': gender,
        'session_minutes': sessionMinutes,
        'session_duration_min': sessionMinutes,
        'onboarding_complete': true,
        'injuries': injuries.where((i) => i != 'None').toList(),
        'medical_problems': medicalProblems,
        'medical_consent': medicalConsent,
        'area': area,
        'city': city,
        'postal_code': postalCode,
        'block_no': blockNo,
        'building_name': buildingName,
        'state': state,
        'country': country,
        'train_place': trainPlace,
        'training_place': trainPlace,
        'address_line': joinAddressLine(
          blockNo: blockNo,
          buildingName: buildingName,
          area: area,
          city: city,
          postalCode: postalCode,
          state: state,
          country: country,
        ),
        'address_country': country.trim().isEmpty ? 'India' : country.trim(),
      };
}

String joinAddressLine({
  String blockNo = '',
  String buildingName = '',
  String area = '',
  String city = '',
  String postalCode = '',
  String state = '',
  String country = '',
}) {
  final joined = _addressParts(
    [blockNo, buildingName, area, city, postalCode, state, country],
  );
  if (joined.length <= maxAddressLineLength) return joined;
  return joined.substring(0, maxAddressLineLength);
}

String _addressParts(List<String> parts) => [
      for (final part in parts)
        if (part.trim().isNotEmpty) part.trim(),
    ].join(', ');

/// Field errors for an address form, including a line too long to save.
Map<AddressField, String> addressFormErrors({
  String blockNo = '',
  required String house,
  required String area,
  required String country,
  required String state,
  required String city,
  required String postal,
}) =>
    addressErrors(
      house: house,
      area: area,
      country: country,
      state: state,
      city: city,
      postal: postal,
      joinedLength: _addressParts(
        [blockNo, house, area, city, postal, state, country],
      ).length,
    );

class ParsedAddress {
  const ParsedAddress({
    this.building = '',
    this.area = '',
    this.city = '',
    this.postalCode = '',
    this.state = '',
    this.country = 'India',
  });

  final String building;
  final String area;
  final String city;
  final String postalCode;
  final String state;
  final String country;
}

/// Backend returns the whole `address_line` as `city`. Parse it back when needed.
///
/// [joinAddressLine] writes: house, area, city, PIN, state, country. The state
/// is therefore whatever follows the PIN. Some older lines hold the state
/// before the PIN; [knownStates] is used to spot those.
ParsedAddress parseSavedAddress({
  String building = '',
  String area = '',
  String city = '',
  String postalCode = '',
  String state = '',
  String country = 'India',
  Iterable<String> knownStates = const [],
}) {
  final rawCity = city.trim();
  final filledBuilding = building.trim();
  final filledArea = area.trim();
  final filledPin = postalCode.trim();
  final filledCountry = country.trim().isEmpty ? 'India' : country.trim();
  final looksJoined = rawCity.contains(',') &&
      (filledBuilding.isEmpty ||
          (filledPin.isNotEmpty && rawCity.contains(filledPin)) ||
          rawCity.split(',').length >= 3);
  if (!looksJoined) {
    return ParsedAddress(
      building: filledBuilding,
      area: filledArea,
      city: rawCity,
      postalCode: filledPin,
      state: state.trim(),
      country: filledCountry,
    );
  }
  final parts = [
    for (final part in rawCity.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  var nextCountry = filledCountry;
  if (parts.isNotEmpty &&
      (parts.last.toLowerCase() == filledCountry.toLowerCase() ||
          parts.last.toLowerCase() == 'india')) {
    nextCountry = parts.removeLast();
  }
  var nextPin = filledPin;
  var nextState = state.trim();
  // House, area and city come first, so other formats only count after them.
  var pinIndex = parts.lastIndexWhere(
    (p) => matchesPostalFormat(p, nextCountry),
  );
  if (pinIndex < 3) {
    pinIndex = parts.lastIndexWhere((p) => RegExp(r'^\d{4,6}$').hasMatch(p));
  }
  // The first part is the house, even when it is only a number.
  if (pinIndex > 0) {
    nextPin = parts[pinIndex];
    final afterPin = parts.sublist(pinIndex + 1).join(', ');
    if (afterPin.isNotEmpty) nextState = afterPin;
    parts.removeRange(pinIndex, parts.length);
  }
  if (nextState.isEmpty && parts.length >= 4) {
    final last = parts.last.toLowerCase();
    if (knownStates.any((s) => s.toLowerCase() == last)) {
      nextState = parts.removeLast();
    }
  }
  var nextBuilding = filledBuilding;
  var nextArea = filledArea;
  var nextCity = '';
  if (parts.length >= 3) {
    // The house line can hold commas, so read city and area from the end.
    nextCity = parts.last;
    nextArea = nextArea.isEmpty ? parts[parts.length - 2] : nextArea;
    nextBuilding = nextBuilding.isEmpty
        ? parts.sublist(0, parts.length - 2).join(', ')
        : nextBuilding;
  } else if (parts.length == 2) {
    nextBuilding = nextBuilding.isEmpty ? parts[0] : nextBuilding;
    nextCity = parts[1];
  } else if (parts.length == 1) {
    nextCity = parts[0];
  }
  return ParsedAddress(
    building: nextBuilding,
    area: nextArea,
    city: nextCity,
    postalCode: nextPin,
    state: nextState,
    country: nextCountry,
  );
}

class AuthState {
  const AuthState({
    required this.status,
    this.phone,
    this.email,
    this.debugOtp,
    this.user,
    this.error,
    this.busy = false,
    this.isMock = false,
    this.entitlements,
  });

  final AuthStatus status;
  final String? phone;
  final String? email;
  final String? debugOtp;
  final AuthUser? user;
  final String? error;
  final bool busy;
  final bool isMock;
  final MemberEntitlements? entitlements;

  static const initial = AuthState(status: AuthStatus.booting);

  bool get isOnboarding =>
      status == AuthStatus.needsSignup ||
      status == AuthStatus.needsPlanGeneration;

  AuthState copyWith({
    AuthStatus? status,
    String? phone,
    String? email,
    String? debugOtp,
    AuthUser? user,
    String? error,
    bool? busy,
    bool? isMock,
    MemberEntitlements? entitlements,
    bool clearError = false,
    bool clearDebugOtp = false,
    bool clearUser = false,
    bool clearEntitlements = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      debugOtp: clearDebugOtp ? null : (debugOtp ?? this.debugOtp),
      user: clearUser ? null : (user ?? this.user),
      error: clearError ? null : (error ?? this.error),
      busy: busy ?? this.busy,
      isMock: isMock ?? this.isMock,
      entitlements: clearEntitlements
          ? null
          : (entitlements ?? this.entitlements),
    );
  }
}

String normalizePhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10) return '+91$digits';
  if (digits.length == 12 && digits.startsWith('91')) return '+$digits';
  if (raw.trim().startsWith('+') && digits.length >= 10) return '+$digits';
  return raw.trim();
}

/// Nest OTP DTO requires 10–15 digits (no `+` / country prefix symbols).
String nestOtpPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  }
  if (digits.length > 15) digits = digits.substring(digits.length - 15);
  return digits;
}

String authStatusRoute(AuthStatus status) {
  switch (status) {
    case AuthStatus.booting:
      return '/splash';
    case AuthStatus.unauthenticated:
      return '/login';
    case AuthStatus.awaitingOtp:
      return '/otp';
    case AuthStatus.needsSignup:
      return '/signup';
    case AuthStatus.needsPlanGeneration:
      return '/signup/plan';
    case AuthStatus.authenticated:
      return '/app/home';
  }
}
