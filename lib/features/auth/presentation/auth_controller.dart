import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/onboarding_store.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../home/presentation/notifications_screen.dart';
import '../../onboarding/data/onboarding_repository.dart';
import '../../onboarding/domain/signup_draft.dart';
import '../../onboarding/presentation/signup_controller.dart';
import '../../plan_setup/data/equipment_draft_store.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../../workout/presentation/workout_session_controller.dart';
import '../data/auth_repository.dart';
import '../data/mock_auth.dart';
import '../domain/auth_models.dart';

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => AuthState.initial;

  AuthRepository get _repo => ref.read(authRepositoryProvider);
  OnboardingRepository get _onboarding =>
      ref.read(onboardingRepositoryProvider);
  OnboardingStore get _gates => ref.read(onboardingStoreProvider);

  String _mockProfileKey(String phone) => 'mock_profile_done_$phone';

  void _clearMemberCaches() {
    try {
      ref.read(final9PrefsProvider.notifier).cancelPendingSync();
    } catch (_) {}
    ref.invalidate(memberDashboardProvider);
    ref.invalidate(equipmentListProvider);
    ref.invalidate(final9PrefsProvider);
    ref.invalidate(equipmentDraftProvider);
    ref.invalidate(workoutSessionProvider);
    ref.invalidate(pocketUiProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(signupControllerProvider);
  }

  Future<AuthStatus> _resolveMockGate(String phone) async {
    final prefs = await SharedPreferences.getInstance();
    final profileDone = prefs.getBool(_mockProfileKey(phone)) == true ||
        await _gates.isSignupDone(phone);
    if (!profileDone) return AuthStatus.needsSignup;
    if (!await _gates.isPlanDone(phone)) {
      return AuthStatus.needsPlanGeneration;
    }
    return AuthStatus.authenticated;
  }

  Future<AuthStatus> _resolveAfterAuth(
    String phone, {
    bool isMock = false,
    OtpVerifyResult? verify,
  }) async {
    if (isMock || await _repo.isMockSession()) {
      return _resolveMockGate(phone);
    }
    if (verify != null && verify.needsSignup) {
      return AuthStatus.needsSignup;
    }
    try {
      return await _onboarding.resolveGate(phone);
    } on ApiFailure {
      rethrow;
    }
  }

  Future<void> bootstrap() async {
    state = state.copyWith(status: AuthStatus.booting, clearError: true);
    try {
      final user = await _repo.restoreSession();
      if (user != null) {
        final phone = await ref.read(tokenStoreProvider).readPhone();
        if (phone == null || phone.isEmpty) {
          state = const AuthState(status: AuthStatus.unauthenticated);
          return;
        }
        final mock = await _repo.isMockSession();
        MemberEntitlements? ents;
        if (!mock) {
          try {
            ents = await _repo.fetchEntitlements();
          } catch (_) {}
        } else {
          ents = const MemberEntitlements(hasActiveHomeSubscription: true);
        }
        final gate = await _resolveAfterAuth(phone, isMock: mock);
        state = AuthState(
          status: gate,
          user: user,
          phone: phone,
          isMock: mock,
          entitlements: ents,
        );
      } else {
        state = const AuthState(status: AuthStatus.unauthenticated);
      }
    } on ApiFailure catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error:
            'Session/onboarding check failed (${e.endpoint}): ${e.message}.',
      );
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: e.toString(),
      );
    }
  }

  /// Opens OTP screen with fixed demo phone + OTP (no API).
  Future<void> startMockOtpLogin() async {
    await _gates.setSignupDone(MockAuth.phone, value: false);
    await _gates.setPlanDone(MockAuth.phone, value: false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_mockProfileKey(MockAuth.phone));
    state = AuthState(
      status: AuthStatus.awaitingOtp,
      phone: MockAuth.phone,
      debugOtp: MockAuth.otp,
      isMock: true,
    );
  }

  /// Marks all demo gates done and jumps straight to Home tabs.
  Future<void> enterMockHome() async {
    state = state.copyWith(busy: true, clearError: true);
    await _repo.verifyMockOtp();
    await _gates.setSignupDone(MockAuth.phone);
    await _gates.setEquipmentDone(MockAuth.phone);
    await _gates.setPlanDone(MockAuth.phone);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_mockProfileKey(MockAuth.phone), true);
    state = AuthState(
      status: AuthStatus.authenticated,
      phone: MockAuth.phone,
      user: MockAuth.user,
      isMock: true,
      busy: false,
    );
  }

  Future<bool> requestOtp(String rawPhone) async {
    state = state.copyWith(busy: true, clearError: true, clearDebugOtp: true);
    final phone = normalizePhone(rawPhone);
    // Mock test phone (9999999999) still hits Nest when API is configured —
    // local-only demo is only the offline fallback.
    try {
      final result = await _repo.requestOtp(rawPhone);
      state = state.copyWith(
        status: AuthStatus.awaitingOtp,
        phone: phone,
        debugOtp: result.debugOtp ??
            (MockAuth.isMockPhone(phone) ? MockAuth.otp : null),
        busy: false,
        isMock: false,
      );
      return true;
    } on ApiFailure catch (e) {
      // Only offline demo when API host is not configured.
      if (MockAuth.isMockPhone(phone) && ApiConfig.baseUrl.isEmpty) {
        state = AuthState(
          status: AuthStatus.awaitingOtp,
          phone: phone,
          busy: false,
          isMock: true,
          debugOtp: MockAuth.otp,
        );
        return true;
      }
      state = state.copyWith(
        busy: false,
        error: e.message.isNotEmpty
            ? e.message
            : 'Could not send the OTP. Check the number and try again.',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        busy: false,
        error: 'Could not send the OTP. Check the number and try again.',
      );
      return false;
    }
  }

  Future<bool> requestEmailOtp(String rawEmail) async {
    state = state.copyWith(busy: true, clearError: true, clearDebugOtp: true);
    final email = rawEmail.trim().toLowerCase();
    if (!email.contains('@')) {
      state = state.copyWith(
        busy: false,
        error: 'Enter a verified email.',
      );
      return false;
    }
    try {
      final result = await _repo.requestEmailOtp(email);
      final phone = result.phone.isEmpty ? email : result.phone;
      state = state.copyWith(
        status: AuthStatus.awaitingOtp,
        phone: phone,
        email: email,
        debugOtp: result.debugOtp,
        busy: false,
        isMock: false,
      );
      return true;
    } on ApiFailure catch (e) {
      state = state.copyWith(
        busy: false,
        error: e.message.isNotEmpty
            ? e.message
            : 'Could not send the OTP. Check the email and try again.',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        busy: false,
        error: 'Could not send the OTP. Check the email and try again.',
      );
      return false;
    }
  }

  Future<bool> verifyOtp(String code) async {
    final phone = state.phone;
    if (phone == null || phone.isEmpty) {
      state = state.copyWith(error: 'Request OTP first');
      return false;
    }
    state = state.copyWith(busy: true, clearError: true);

    // Prefer live Nest JWT (beige mock OTP 9999999999/123456) so plan generate
    // hits /plans/generate — not local DemoMemberData.
    if (ApiConfig.baseUrl.isNotEmpty) {
      try {
        final email = state.email;
        final result = email != null && email.contains('@')
            ? await _repo.verifyEmailOtp(
                email: email,
                phone: phone,
                code: code,
              )
            : await _repo.verifyOtp(phone: phone, code: code);
        final ents = MemberEntitlements.fromJson(result.entitlements);
        _clearMemberCaches();
        final gate = await _resolveAfterAuth(phone, verify: result);
        state = AuthState(
          status: gate,
          phone: phone,
          user: result.user,
          entitlements: ents,
          isMock: false,
        );
        return true;
      } on ApiFailure catch (e) {
        // Only fall back to offline demo for the known mock OTP/phone.
        final allowOfflineDemo = ApiConfig.baseUrl.isEmpty &&
            MockAuth.isMockPhone(phone) &&
            MockAuth.isMockOtp(code);
        if (!allowOfflineDemo) {
          state = state.copyWith(
            busy: false,
            error: e.statusCode == 401
                ? 'That OTP did not match. Try again.'
                : e.message,
            status: AuthStatus.awaitingOtp,
          );
          return false;
        }
      } catch (e) {
        final allowOfflineDemo = ApiConfig.baseUrl.isEmpty &&
            MockAuth.isMockPhone(phone) &&
            MockAuth.isMockOtp(code);
        if (!allowOfflineDemo) {
          state = state.copyWith(
            busy: false,
            error: e.toString(),
            status: AuthStatus.awaitingOtp,
          );
          return false;
        }
      }
    }

    if (state.isMock ||
        (MockAuth.isMockPhone(phone) && MockAuth.isMockOtp(code))) {
      try {
        final result = await _repo.verifyMockOtp(phone: phone);
        _clearMemberCaches();
        final gate = await _resolveMockGate(phone);
        state = AuthState(
          status: gate,
          phone: phone,
          user: result.user,
          isMock: true,
        );
        return true;
      } catch (e) {
        state = state.copyWith(
          busy: false,
          error: e.toString(),
          status: AuthStatus.awaitingOtp,
        );
        return false;
      }
    }

    state = state.copyWith(
      busy: false,
      error: 'That OTP did not match. Try again.',
      status: AuthStatus.awaitingOtp,
    );
    return false;
  }

  Future<void> setAuthGate(AuthStatus status) async {
    state = state.copyWith(status: status, clearError: true, busy: false);
  }

  Future<bool> completeHomeOnboarding(HomeOnboardingPayload payload) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      if (state.isMock || await _repo.isMockSession()) {
        final phone = state.phone ?? MockAuth.phone;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_mockProfileKey(phone), true);
        await _seedFinal9PrefsFromOnboarding(payload);
        final user = state.user?.copyWith(fullName: payload.fullName);
        await _gates.setSignupDone(phone);
        state = state.copyWith(
          status: AuthStatus.needsPlanGeneration,
          user: user,
          busy: false,
          isMock: true,
        );
        return true;
      }
      await _onboarding.submitHomeOnboarding(payload);
      await _seedFinal9PrefsFromOnboarding(payload);
      final phone = state.phone;
      if (phone != null) await _gates.setSignupDone(phone);
      final user = state.user?.copyWith(fullName: payload.fullName);
      state = state.copyWith(
        status: AuthStatus.needsPlanGeneration,
        user: user,
        busy: false,
      );
      return true;
    } on ApiFailure catch (e) {
      state = state.copyWith(
        busy: false,
        error: e.message.isEmpty
            ? 'Could not save your profile. Try again.'
            : e.message,
      );
      return false;
    }
  }

  Future<void> _seedFinal9PrefsFromOnboarding(
    HomeOnboardingPayload payload,
  ) async {
    final store = ref.read(final9PrefsStoreProvider);
    final current = await store.load();
    final injuries = payload.injuries.isEmpty
        ? const ['None']
        : payload.injuries;
    await store.save(
      current.copyWith(
        goal: goalLabelFromApi(payload.goal),
        sessionMinutes: payload.sessionMinutes,
        injuries: injuries,
        medicalProblems: payload.medicalProblems,
        medicalConsent: payload.medicalConsent,
      ),
    );
    ref.invalidate(final9PrefsProvider);
  }

  Future<bool> completeEquipmentSetup({bool skip = false}) async {
    final phone = state.phone;
    if (phone == null) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await _onboarding.skipOrCompleteEquipment(phone);
      state = state.copyWith(
        status: AuthStatus.needsPlanGeneration,
        busy: false,
      );
      return true;
    } on ApiFailure catch (e) {
      state = state.copyWith(busy: false, error: e.message);
      return false;
    }
  }

  /// Saves S02–S16 to Vercel profile, runtime, and equipment, then opens S17.
  Future<bool> finishSignup(SignupDraft draft) async {
    final phone = state.phone;
    if (phone == null) return false;
    state = state.copyWith(busy: true, clearError: true);
    final payload = draft.toPayload();
    try {
      final mock = state.isMock || await _repo.isMockSession();
      if (!mock) {
        await _onboarding.submitHomeOnboarding(payload);
        final cardioNames = <String>[
          for (final cat in EquipmentCatalogRegistry.activeCategories)
            if (cat.id == 'cardio')
              for (final item in cat.items)
                if (draft.cardioIds.contains(item.id)) item.name,
        ];
        // An older unfinished signup can still hold accessories. Gym-fixed
        // ones are added back by selectionToEquipmentRows.
        final equipmentIds = [
          for (final id in draft.equipmentIds)
            if (!isAccessoryEquipmentId(id)) id,
        ];
        final rows = draft.trainPlace == 'none'
            ? <EquipmentPersistRow>[]
            : selectionToEquipmentRows(
                [...equipmentIds, ...draft.cardioIds],
                placeIsGym: draft.trainPlace == 'gym',
              );
        await ref.read(pocketMemberRepositoryProvider).replaceEquipment(
              rows.map((r) => r.toApiJson()).toList(),
              place: draft.trainPlace,
            );
        await ref.read(pocketMemberRepositoryProvider).updateRuntime({
          ...draft.runtimePatch(),
          'equipment_ids': equipmentIds,
          'cardio_names': cardioNames,
          'equip_setup_complete': true,
        });
        await _gates.setFirstPlanType(phone, draft.planType);
      }
      await _seedFinal9PrefsFromOnboarding(payload);
      try {
        await ref.read(pocketUiProvider.notifier).patch(
              ref.read(pocketUiProvider).copyWith(
                    guardianConsent: draft.guardianConsent || !draft.isMinor,
                    heightUnit: draft.heightUnit,
                  ),
            );
      } catch (_) {}
      final store = ref.read(final9PrefsStoreProvider);
      final current = await store.load();
      await store.save(
        current.copyWith(
          planType: draft.planType,
          cardioEnabled: true,
          safetyWarningEnabled: true,
          reminderEnabled: draft.reminderEnabled,
          reminderHour: draft.reminderHour,
          reminderMinute: draft.reminderMinute,
          sessionMinutes: draft.sessionMinutes,
          weightUnit: draft.weightUnit,
        ),
      );
      ref.invalidate(final9PrefsProvider);
      await _gates.setSignupDone(phone);
      await _gates.setEquipmentDone(phone);
      if (mock) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_mockProfileKey(phone), true);
        await prefs.setString(
          'pocket_mock_profile',
          jsonEncode({
            ...payload.toApiJson(),
            'phone': phone,
            'onboarding_complete': true,
          }),
        );
      }
      await SignupDraftStore().clear();
      state = state.copyWith(
        status: AuthStatus.needsPlanGeneration,
        user: state.user?.copyWith(fullName: payload.fullName),
        busy: false,
        isMock: mock,
      );
      return true;
    } on ApiFailure catch (e) {
      state = state.copyWith(
        busy: false,
        error: e.message.isEmpty
            ? 'Could not save your answers. Try again.'
            : e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(busy: false, error: e.toString());
      return false;
    }
  }

  Future<bool> saveEquipmentSelections(
    List<String> catalogItemIds, {
    bool placeIsGym = true,
  }) async {
    final phone = state.phone;
    if (phone == null) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      if (!(state.isMock || await _repo.isMockSession())) {
        final rows = selectionToEquipmentRows(
          catalogItemIds,
          placeIsGym: placeIsGym,
        );
        await ref.read(pocketMemberRepositoryProvider).replaceEquipment(
              rows.map((r) => r.toApiJson()).toList(),
              place: placeIsGym ? 'gym' : 'home',
            );
      }
      await _onboarding.skipOrCompleteEquipment(phone);
      state = state.copyWith(
        status: AuthStatus.needsPlanGeneration,
        busy: false,
      );
      return true;
    } on ApiFailure catch (e) {
      if (state.isMock || await _repo.isMockSession()) {
        await _onboarding.skipOrCompleteEquipment(phone);
        state = state.copyWith(
          status: AuthStatus.needsPlanGeneration,
          busy: false,
        );
        return true;
      }
      state = state.copyWith(busy: false, error: e.message);
      return false;
    }
  }

  Future<bool> completePlanGeneration() async {
    final phone = state.phone;
    if (phone == null) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      // Offline local demo only — live JWT always generates on Nest.
      if (await _repo.isMockSession()) {
        state = state.copyWith(busy: false, isMock: true);
        return true;
      }
      // Prefs seeded from onboarding profile; merge with server profile.
      await _onboarding.completePlanGeneration(phone);
      // Stay on S17 until the reminder Yes / Not now choice.
      state = state.copyWith(busy: false, isMock: false);
      return true;
    } on ApiFailure catch (e) {
      state = state.copyWith(busy: false, error: e.message);
      return false;
    }
  }

  Future<void> finishFirstPlanReminder() async {
    final phone = state.phone;
    if (phone != null) {
      await _gates.setPlanDone(phone);
    }
    state = state.copyWith(status: AuthStatus.authenticated, busy: false);
  }

  Future<void> signOut() async {
    final phone = state.phone;
    _clearMemberCaches();
    await _repo.signOut();
    if (phone != null && phone.isNotEmpty) {
      await _gates.clearForPhone(phone);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_mockProfileKey(phone));
    }
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> returnToLogin({bool clearSession = false}) async {
    if (clearSession ||
        state.isOnboarding ||
        state.status == AuthStatus.authenticated) {
      await signOut();
      return;
    }
    state = AuthState(
      status: AuthStatus.unauthenticated,
      phone: state.phone,
      isMock: state.isMock,
    );
  }
}
