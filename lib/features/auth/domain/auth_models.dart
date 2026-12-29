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
        'address_line': [
          if (blockNo.trim().isNotEmpty) blockNo.trim(),
          if (buildingName.trim().isNotEmpty) buildingName.trim(),
          if (area.trim().isNotEmpty) area.trim(),
          if (city.trim().isNotEmpty) city.trim(),
          if (postalCode.trim().isNotEmpty) postalCode.trim(),
          if (state.trim().isNotEmpty) state.trim(),
          if (country.trim().isNotEmpty) country.trim(),
        ].join(', '),
        'address_country': country.trim().isEmpty ? 'India' : country.trim(),
      };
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
