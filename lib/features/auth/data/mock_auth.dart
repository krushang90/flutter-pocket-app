import '../domain/auth_models.dart';

/// Local demo auth so OTP / UI review works without real SMS.
abstract final class MockAuth {
  static const phone = '+919999999999';
  static const otp = '123456';
  static const demoToken = 'mock-demo-token';

  static const user = AuthUser(
    id: 'mock-demo-user',
    fullName: 'Demo Member',
    phone: phone,
    email: 'demo@pocket.local',
    role: 'member',
  );

  static bool isMockToken(String? value) => value == demoToken;

  static bool isMockOtp(String code) {
    final c = code.trim();
    return c == otp || c == '000000';
  }

  static bool isMockPhone(String? phone) {
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.endsWith('9999999999');
  }
}
