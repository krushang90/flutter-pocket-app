import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/storage/token_store.dart';
import '../domain/auth_models.dart';
import 'mock_auth.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    memberApi: ref.watch(memberApiProvider),
    api: ref.watch(apiClientProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});

class AuthRepository {
  AuthRepository({
    required this.memberApi,
    required this.api,
    required this.tokenStore,
  });

  final MemberApi memberApi;
  final ApiClient api;
  final TokenStore tokenStore;

  Future<OtpVerifyResult> verifyMockOtp({String phone = MockAuth.phone}) async {
    final normalized = normalizePhone(phone);
    await tokenStore.saveToken(MockAuth.demoToken);
    await tokenStore.savePhone(normalized);
    return OtpVerifyResult(token: MockAuth.demoToken, user: MockAuth.user);
  }

  Future<bool> isMockSession() async {
    return MockAuth.isMockToken(await tokenStore.readToken());
  }

  Future<OtpRequestResult> requestOtp(String phone) async {
    final normalized = normalizePhone(phone);
    // Nest RequestOtpDto: /^\d{10,15}$/ — digits only (no +91).
    final nestPhone = nestOtpPhone(normalized);
    try {
      final data = await memberApi.requestMemberOtp(nestPhone);
      return OtpRequestResult(
        phone: '${data['phone'] ?? nestPhone}',
        debugOtp: data['debug_otp'] as String?,
        message: data['message'] as String?,
        accountExists: data['account_exists'] == true,
      );
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.otpRequest);
    }
  }

  Future<OtpRequestResult> requestEmailOtp(String email) async {
    final normalized = email.trim().toLowerCase();
    try {
      final data = await memberApi.requestMemberEmailOtp(normalized);
      return OtpRequestResult(
        phone: '${data['phone'] ?? ''}',
        debugOtp: data['debug_otp'] as String?,
        message: data['message'] as String?,
        accountExists: true,
      );
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.otpRequest);
    }
  }

  Future<OtpVerifyResult> verifyEmailOtp({
    required String email,
    required String phone,
    required String code,
  }) async {
    try {
      final data = await memberApi.verifyMemberEmailOtp(
        email: email.trim().toLowerCase(),
        code: code.trim(),
      );
      final token = _tokenFromOtpPayload(data);
      final user = _userFromOtpPayload(data, fallbackPhone: phone);
      if (token.isEmpty || user == null) {
        throw ApiFailure(
          data['message']?.toString() ?? 'Could not finish signing in. Try again.',
          endpoint: ApiEndpoints.otpVerify,
        );
      }
      await tokenStore.saveToken(token);
      await tokenStore.savePhone(phone);
      return OtpVerifyResult(token: token, user: user);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.otpVerify);
    }
  }

  Future<OtpVerifyResult> verifyOtp({
    required String phone,
    required String code,
  }) async {
    final normalized = normalizePhone(phone);
    final nestPhone = nestOtpPhone(normalized);
    try {
      final data = await memberApi.verifyMemberOtp(
        phone: nestPhone,
        code: code.trim(),
      );

      final needsSignup = data['needs_signup'] == true;
      final signupToken = data['signup_token'] as String?;
      final needsMembership = data['needs_membership'] == true;
      final needsPathChoice = data['needs_path_choice'] == true;
      Map<String, dynamic>? entitlements;
      final entsRaw = data['entitlements'];
      if (entsRaw is Map) {
        entitlements = Map<String, dynamic>.from(entsRaw);
      }

      // New account: complete signup then continue with issued JWT.
      if (needsSignup &&
          signupToken != null &&
          signupToken.isNotEmpty &&
          _tokenFromOtpPayload(data).isEmpty) {
        final digits = normalized.replaceAll(RegExp(r'\D'), '');
        final signup = await memberApi.completeMemberSignup(
          signupToken: signupToken,
          fullName: 'Pocket Member',
          email: '$digits@pocket.member',
        );
        final token = _tokenFromOtpPayload(signup);
        final user = _userFromOtpPayload(signup, fallbackPhone: normalized);
        if (token.isEmpty || user == null) {
          throw ApiFailure(
            'Could not finish signing in. Try again.',
            endpoint: ApiEndpoints.memberSignup,
          );
        }
        await tokenStore.saveToken(token);
        await tokenStore.savePhone(normalized);
        final signupEnts = signup['entitlements'];
        return OtpVerifyResult(
          token: token,
          user: user,
          needsSignup: false,
          entitlements: signupEnts is Map
              ? Map<String, dynamic>.from(signupEnts)
              : entitlements,
          needsMembership: needsMembership,
          needsPathChoice: needsPathChoice,
        );
      }

      final token = _tokenFromOtpPayload(data);
      final user = _userFromOtpPayload(data, fallbackPhone: normalized);
      if (token.isEmpty || user == null) {
        throw ApiFailure(
          data['message']?.toString() ??
              'Invalid OTP response from API (missing token/user).',
          endpoint: ApiEndpoints.otpVerify,
        );
      }
      await tokenStore.saveToken(token);
      await tokenStore.savePhone(normalized);
      return OtpVerifyResult(
        token: token,
        user: user,
        needsSignup: needsSignup,
        signupToken: signupToken,
        entitlements: entitlements,
        needsMembership: needsMembership,
        needsPathChoice: needsPathChoice,
      );
    } catch (e) {
      if (e is ApiFailure) rethrow;
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.otpVerify);
    }
  }

  /// Nest returns `accessToken` + `member`; legacy used `token` + `user`.
  static String _tokenFromOtpPayload(Map<String, dynamic> data) {
    final raw = data['accessToken'] ?? data['access_token'] ?? data['token'];
    return '${raw ?? ''}'.trim();
  }

  static AuthUser? _userFromOtpPayload(
    Map<String, dynamic> data, {
    required String fallbackPhone,
  }) {
    final raw = data['member'] ?? data['user'];
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final id = '${map['id'] ?? ''}'.trim();
      if (id.isEmpty) return null;
      return AuthUser(
        id: id,
        fullName: (map['display_name'] ?? map['full_name'] ?? map['name'])
            as String?,
        email: map['email'] as String?,
        phone: (map['phone'] as String?) ?? fallbackPhone,
        role: map['role'] as String?,
      );
    }
    return null;
  }

  Future<MemberEntitlements> fetchEntitlements() async {
    if (await isMockSession()) {
      return const MemberEntitlements(hasActiveHomeSubscription: true);
    }
    try {
      final data = await memberApi.fetchMemberEntitlements();
      return MemberEntitlements.fromJson(data);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/member-app/entitlements');
    }
  }

  Future<AuthUser?> restoreSession() async {
    final token = await tokenStore.readToken();
    if (token == null || token.isEmpty) return null;
    if (MockAuth.isMockToken(token)) {
      final phone = await tokenStore.readPhone();
      return AuthUser(
        id: MockAuth.user.id,
        fullName: MockAuth.user.fullName,
        email: MockAuth.user.email,
        phone: phone ?? MockAuth.user.phone,
        role: MockAuth.user.role,
      );
    }
    try {
      // Nest has GET /members/me (not /auth/me). Prefer Nest, soft-fall to legacy.
      Map<String, dynamic> data;
      try {
        data = await memberApi.fetchHomeGymProfile();
      } on ApiFailure catch (e) {
        if (e.statusCode == 404) {
          data = await memberApi.fetchAuthMe();
        } else {
          rethrow;
        }
      }
      final userJson = data['member'] ?? data['user'] ?? data['profile'] ?? data;
      if (userJson is! Map) {
        await tokenStore.clearToken();
        return null;
      }
      final user = AuthUser.fromJson(Map<String, dynamic>.from(userJson));
      if (user.id.isEmpty) {
        await tokenStore.clearToken();
        return null;
      }
      return user;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await tokenStore.clearToken();
        return null;
      }
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.membersMe);
    } on ApiFailure catch (e) {
      if (e.statusCode == 401) {
        await tokenStore.clearToken();
        return null;
      }
      rethrow;
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.membersMe);
    }
  }

  Future<void> signOut() => tokenStore.clearToken();
}
