import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    try {
      final data = await memberApi.requestMemberOtp(normalized);
      return OtpRequestResult(
        phone: '${data['phone'] ?? normalized}',
        debugOtp: data['debug_otp'] as String?,
        message: data['message'] as String?,
        accountExists: data['account_exists'] == true,
      );
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/member-app/otp/request');
    }
  }

  Future<OtpVerifyResult> verifyOtp({
    required String phone,
    required String code,
  }) async {
    final normalized = normalizePhone(phone);
    try {
      final data = await memberApi.verifyMemberOtp(
        phone: normalized,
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
          (data['token'] == null || '${data['token']}'.isEmpty)) {
        final digits = normalized.replaceAll(RegExp(r'\D'), '');
        final signup = await memberApi.completeMemberSignup(
          signupToken: signupToken,
          fullName: 'Pocket Member',
          email: '$digits@pocket.member',
        );
        final token = signup['token'] as String?;
        final userJson = signup['user'];
        if (token == null || token.isEmpty || userJson is! Map) {
          throw ApiFailure(
            'Signup succeeded but token/user missing. Ask for backend help.',
            endpoint: '/member-app/signup',
          );
        }
        final user = AuthUser.fromJson(Map<String, dynamic>.from(userJson));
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

      final token = data['token'] as String?;
      final userJson = data['user'];
      if (token == null || token.isEmpty || userJson is! Map) {
        throw ApiFailure(
          data['message']?.toString() ??
              'Invalid OTP response from API (missing token/user).',
          endpoint: '/member-app/otp/verify',
        );
      }
      final user = AuthUser.fromJson(Map<String, dynamic>.from(userJson));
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
      throw mapDioToApiFailure(e, endpoint: '/member-app/otp/verify');
    }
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
      final data = await memberApi.fetchAuthMe();
      final userJson = data['user'] ?? data;
      if (userJson is! Map) {
        await tokenStore.clearToken();
        return null;
      }
      return AuthUser.fromJson(Map<String, dynamic>.from(userJson));
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await tokenStore.clearToken();
        return null;
      }
      throw mapDioToApiFailure(e, endpoint: '/auth/me');
    } on ApiFailure catch (e) {
      if (e.statusCode == 401) {
        await tokenStore.clearToken();
        return null;
      }
      rethrow;
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/auth/me');
    }
  }

  Future<void> signOut() => tokenStore.clearToken();
}
