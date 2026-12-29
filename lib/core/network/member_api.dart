import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/api_endpoints.dart';
import 'api_client.dart';
import 'api_exception_mapper.dart';

/// Thin Pocket Member API — mirrors `packages/mobile-shared/src/api.ts`
/// routes used by the Member APK (auth / member-app / home-gym / home-app).
final memberApiProvider = Provider<MemberApi>((ref) {
  return MemberApi(ref.watch(apiClientProvider));
});

class MemberApi {
  MemberApi(this._api);

  final ApiClient _api;

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _get(String path) async {
    try {
      final res = await _api.get<dynamic>(path);
      final data = res.data;
      if (data is String) {
        throw ApiFailure(
          sanitizeApiMessage(data),
          statusCode: res.statusCode,
          endpoint: path,
        );
      }
      return _asMap(data);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<Map<String, dynamic>> _post(
    String path, {
    Object? data,
    Duration? receiveTimeout,
  }) async {
    try {
      final res = await _api.post<dynamic>(
        path,
        data: data,
        receiveTimeout: receiveTimeout,
      );
      final body = res.data;
      if (body is String) {
        throw ApiFailure(
          sanitizeApiMessage(body),
          statusCode: res.statusCode,
          endpoint: path,
        );
      }
      return _asMap(body);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<Map<String, dynamic>> _patch(
    String path, {
    Object? data,
  }) async {
    try {
      final res = await _api.patch<dynamic>(path, data: data);
      return _asMap(res.data);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<Map<String, dynamic>> _put(
    String path, {
    Object? data,
  }) async {
    try {
      final res = await _api.put<dynamic>(path, data: data);
      return _asMap(res.data);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<void> _delete(String path) async {
    try {
      await _api.delete<dynamic>(path);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  // ── Auth (Pocket Nest: /auth/otp/*) ───────────────────────────────

  Future<Map<String, dynamic>> loginWithPassword({
    required String email,
    required String password,
  }) =>
      _post(ApiEndpoints.authLogin, data: {
        'email': email,
        'password': password,
      });

  /// Legacy home-gym only — Nest uses [fetchHomeGymProfile] → `/members/me`.
  Future<Map<String, dynamic>> fetchAuthMe() => _get(ApiEndpoints.authMe);

  Future<Map<String, dynamic>> fetchMembersMe() =>
      _get(ApiEndpoints.membersMe);

  Future<Map<String, dynamic>> requestMemberOtp(String phone) =>
      _post(ApiEndpoints.otpRequest, data: {'phone': phone});

  Future<Map<String, dynamic>> requestMemberEmailOtp(String email) =>
      _post(ApiEndpoints.otpRequest, data: {'email': email});

  Future<Map<String, dynamic>> verifyMemberOtp({
    required String phone,
    required String code,
  }) =>
      _post(ApiEndpoints.otpVerify, data: {
        'phone': phone,
        'code': code,
      });

  Future<Map<String, dynamic>> verifyMemberEmailOtp({
    required String email,
    required String code,
  }) =>
      _post(ApiEndpoints.otpVerify, data: {
        'email': email,
        'code': code,
      });

  Future<Map<String, dynamic>> completeMemberSignup({
    required String signupToken,
    required String fullName,
    required String email,
    String? planCode,
  }) {
    final body = <String, dynamic>{
      'signup_token': signupToken,
      'full_name': fullName,
      'email': email,
    };
    if (planCode != null && planCode.isNotEmpty) {
      body['plan_code'] = planCode;
    }
    return _post(ApiEndpoints.memberSignup, data: body);
  }

  Future<Map<String, dynamic>> fetchMemberEntitlements() async {
    try {
      return await _get(ApiEndpoints.entitlements);
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return {
        'ok': true,
        'has_active_home_subscription': true,
        'home_subscription': {'is_active': true, 'plan_code': 'pocket'},
      };
    }
  }

  // ── Plans (Pocket Nest: /plans/*) ─────────────────────────────────

  Future<Map<String, dynamic>> generatePlan(Map<String, dynamic> body) {
    if (body.isEmpty) {
      throw ApiFailure(
        'Plan generate requires a non-empty body (goal, plan_type, …).',
        endpoint: ApiEndpoints.plansGenerate,
      );
    }
    return _post(
      ApiEndpoints.plansGenerate,
      data: body,
      receiveTimeout: const Duration(seconds: 120),
    );
  }

  Future<Map<String, dynamic>> fetchActivePlan() =>
      _get(ApiEndpoints.plansActive);

  // ── Profile / runtime (legacy home-gym + Nest /members/me) ────────

  Future<Map<String, dynamic>> fetchHomeGymProfile() async {
    try {
      return await _get(ApiEndpoints.membersMe);
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return _get(ApiEndpoints.homeGymProfile);
    }
  }

  Future<Map<String, dynamic>> updateHomeGymProfile(
    Map<String, dynamic> data,
  ) async {
    final nestBody = _nestProfilePatch(data);
    try {
      if (nestBody.isEmpty) {
        return await _get(ApiEndpoints.membersMe);
      }
      return await _patch(ApiEndpoints.membersMe, data: nestBody);
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return _patch(ApiEndpoints.homeGymProfile, data: data);
    }
  }

  /// Nest UpdateProfileDto whitelist (forbidNonWhitelisted).
  Map<String, dynamic> _nestProfilePatch(Map<String, dynamic> data) {
    const keys = <String>{
      'display_name',
      'full_name',
      'email',
      'gender',
      'address_line',
      'address_country',
      'country',
      'goal',
      'experience_level',
      'experience_start_days',
      'training_place',
      'weight_kg',
      'height_cm',
      'weight_unit',
      'height_unit',
      'session_duration_min',
      'cardio_extra_on',
      'pro_workout_on',
      'date_of_birth',
      'dob',
      'guardian_name',
      'guardian_consent',
      'platform_consent_version',
    };
    final out = <String, dynamic>{};
    for (final e in data.entries) {
      if (!keys.contains(e.key)) continue;
      if (e.value != null) out[e.key] = e.value;
    }
    // Common FE aliases → Nest UpdateProfileDto
    if (out['display_name'] == null && data['name'] != null) {
      out['display_name'] = data['name'];
    }
    if (out['display_name'] == null && data['full_name'] != null) {
      out['display_name'] = data['full_name'];
    }
    if (out['session_duration_min'] == null && data['session_minutes'] != null) {
      out['session_duration_min'] = data['session_minutes'];
    }
    if (out['training_place'] == null && data['train_place'] != null) {
      out['training_place'] = data['train_place'];
    }
    if (out['experience_level'] == null && data['experience'] != null) {
      out['experience_level'] = data['experience'];
    }
    if (out['date_of_birth'] == null && data['dob'] != null) {
      out['date_of_birth'] = data['dob'];
    }
    if (out['address_line'] == null && data['city'] != null) {
      out['address_line'] = data['city'];
    }
    if (out['address_country'] == null && data['country'] != null) {
      out['address_country'] = data['country'];
    }
    final gender = '${out['gender'] ?? data['gender'] ?? ''}'.trim();
    if (gender == 'prefer_not' || gender == 'Prefer not to say') {
      out['gender'] = 'prefer_not_to_say';
    }
    return out;
  }

  Future<Map<String, dynamic>> fetchHomeGymRuntime() =>
      _get(ApiEndpoints.membersRuntime);

  Future<Map<String, dynamic>> updateHomeGymRuntime(
    Map<String, dynamic> data,
  ) =>
      _put(ApiEndpoints.membersRuntime, data: _nestRuntimePatch(data));

  /// Nest UpdateRuntimeDto whitelist (forbidNonWhitelisted).
  Map<String, dynamic> _nestRuntimePatch(Map<String, dynamic> data) {
    const keys = <String>{
      'plan_workout_days_done',
      'workout_days_done',
      'shifts_used',
      'unfinished_this_week',
      'mostly_unfinished_streak',
      'weight_check_counter',
      'shifted_day_index',
      'last_medical_reminder_on',
      'last_check_in_on',
    };
    final out = <String, dynamic>{};
    for (final e in data.entries) {
      if (!keys.contains(e.key)) continue;
      if (e.value != null) out[e.key] = e.value;
    }
    return out;
  }

  Future<void> deleteHomeGymAccount() async {
    await _post(ApiEndpoints.membersDelete, data: {'code': '123456'});
  }

  Future<Map<String, dynamic>> deleteAccountWithOtp(String code) =>
      _post(ApiEndpoints.membersDelete, data: {'code': code});

  Future<Map<String, dynamic>> restoreAccount() =>
      _post(ApiEndpoints.membersRestore, data: {});

  Future<Map<String, dynamic>> fetchHomeGymContent() =>
      _get(ApiEndpoints.catalogContent);

  Future<Map<String, dynamic>> fetchHomeGymStats({String range = 'week'}) =>
      _get('${ApiEndpoints.membersStats}?range=${Uri.encodeQueryComponent(range)}');

  Future<Map<String, dynamic>> fetchHomeGymProgress({String range = 'month'}) =>
      _get('${ApiEndpoints.membersProgress}?range=${Uri.encodeQueryComponent(range)}');

  Future<Map<String, dynamic>> postHomeGymAvatar(String dataUrl) =>
      _post(ApiEndpoints.membersAvatar, data: {'data_url': dataUrl});

  Future<Map<String, dynamic>> fetchMemberSettings() =>
      _get(ApiEndpoints.membersSettings);

  Future<Map<String, dynamic>> putMemberSettings(Map<String, dynamic> data) =>
      _put(ApiEndpoints.membersSettings, data: data);

  Future<Map<String, dynamic>> fetchFavourites() =>
      _get(ApiEndpoints.membersFavourites);

  Future<Map<String, dynamic>> putFavourites(List<Map<String, dynamic>> items) =>
      _put(ApiEndpoints.membersFavourites, data: {'items': items});

  Future<Map<String, dynamic>> fetchDontShow() =>
      _get(ApiEndpoints.membersDontShow);

  Future<Map<String, dynamic>> putDontShow(List<String> exerciseIds) =>
      _put(ApiEndpoints.membersDontShow, data: {'exercise_ids': exerciseIds});

  Future<Map<String, dynamic>> showAgainNow(String exerciseId) =>
      _post(ApiEndpoints.membersDontShowNow, data: {'exercise_id': exerciseId});

  Future<Map<String, dynamic>> fetchReminders() =>
      _get(ApiEndpoints.membersReminders);

  Future<Map<String, dynamic>> putReminders(List<Map<String, dynamic>> days) =>
      _put(ApiEndpoints.membersReminders, data: {'days': days});

  Future<Map<String, dynamic>> fetchCustomPlans() =>
      _get(ApiEndpoints.membersCustomPlans);

  Future<Map<String, dynamic>> putCustomPlan(Map<String, dynamic> body) =>
      _put(ApiEndpoints.membersCustomPlans, data: body);

  Future<void> deleteCustomPlan(String area) =>
      _delete(ApiEndpoints.membersCustomPlanArea(area));

  Future<Map<String, dynamic>> fetchInjuries() =>
      _get(ApiEndpoints.membersInjuries);

  Future<Map<String, dynamic>> fetchMedical() =>
      _get(ApiEndpoints.membersMedical);

  Future<Map<String, dynamic>> fetchVoice() =>
      _get(ApiEndpoints.membersVoice);

  Future<Map<String, dynamic>> postVoice(Map<String, dynamic> body) =>
      _post(ApiEndpoints.membersVoice, data: body);

  Future<Map<String, dynamic>> requestPhoneChange(String phone) =>
      _post(ApiEndpoints.membersPhoneRequest, data: {'phone': phone});

  Future<Map<String, dynamic>> verifyPhoneChange({
    required String phone,
    required String code,
  }) =>
      _post(ApiEndpoints.membersPhoneVerify, data: {'phone': phone, 'code': code});

  Future<Map<String, dynamic>> requestEmailChange(String email) =>
      _post(ApiEndpoints.membersEmailRequest, data: {'email': email});

  Future<Map<String, dynamic>> verifyEmailChange({
    required String email,
    required String code,
  }) =>
      _post(ApiEndpoints.membersEmailVerify, data: {'email': email, 'code': code});

  Future<Map<String, dynamic>> postHomeGymPushToken(String token) =>
      _post(ApiEndpoints.homeGymPushToken, data: {'token': token});

  Future<Map<String, dynamic>> subscribeHomeGym(String planCode) =>
      _post(ApiEndpoints.homeGymSubscribe, data: {'plan_code': planCode});

  Future<Map<String, dynamic>> fetchHomeGymEquipment({String? place}) async {
    try {
      final q = place == null || place.isEmpty
          ? ApiEndpoints.membersEquipment
          : '${ApiEndpoints.membersEquipment}?place=${Uri.encodeQueryComponent(place)}';
      return await _get(q);
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return _get(ApiEndpoints.homeGymEquipment);
    }
  }

  /// Nest replace-all for a place (Hybrid Gym/Home).
  Future<Map<String, dynamic>> replaceMembersEquipment({
    required String place,
    required List<String> equipmentItemIds,
  }) =>
      _put(
        ApiEndpoints.membersEquipment,
        data: {
          'place': place,
          'equipment_item_ids': equipmentItemIds,
        },
      );

  /// Rule 7: replace active injuries (UUIDs and/or display labels).
  Future<Map<String, dynamic>> replaceMembersInjuries({
    required List<String> injuryIds,
    List<String>? labels,
  }) =>
      _put(
        ApiEndpoints.membersInjuries,
        data: {
          'injury_ids': injuryIds,
          if (labels != null) 'labels': labels,
        },
      );

  /// Rule 7: replace active medical problems + doctor consent.
  Future<Map<String, dynamic>> replaceMembersMedical({
    required List<String> medicalIds,
    List<String>? labels,
    bool? consent,
  }) =>
      _put(
        ApiEndpoints.membersMedical,
        data: {
          'medical_ids': medicalIds,
          if (labels != null) 'labels': labels,
          if (consent != null) 'consent': consent,
        },
      );

  Future<Map<String, dynamic>> addHomeGymEquipment(
    Map<String, dynamic> row,
  ) =>
      _post(ApiEndpoints.homeGymEquipment, data: row);

  Future<void> deleteHomeGymEquipment(String id) =>
      _delete(ApiEndpoints.homeGymEquipmentItem(id));

  Future<Map<String, dynamic>> fetchHomeGymPlans() async {
    try {
      return await fetchActivePlan();
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return _get(ApiEndpoints.homeGymPlans);
    }
  }

  Future<Map<String, dynamic>> generateHomeGymPlan(
    Map<String, dynamic> body,
  ) {
    if (body.isEmpty) {
      throw ApiFailure(
        'Plan generate requires a non-empty body (goal, plan_type, …).',
        endpoint: ApiEndpoints.plansGenerate,
      );
    }
    return generatePlan(body);
  }

  Future<Map<String, dynamic>> verifyHomeGymPlan(
    Map<String, dynamic> body,
  ) async {
    if (body.isEmpty) {
      throw ApiFailure(
        'Plan verify requires a non-empty body (plan_id / plan).',
        endpoint: ApiEndpoints.homeGymPlansVerify,
      );
    }
    try {
      return await _post(ApiEndpoints.homeGymPlansVerify, data: body);
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return fetchActivePlan();
    }
  }

  // ── Home-app (legacy aliases) ─────────────────────────────────────

  Future<Map<String, dynamic>> fetchHomeAppPlans() =>
      _get(ApiEndpoints.homeAppPlans);

  Future<Map<String, dynamic>> fetchHomeAppWorkout() =>
      _get(ApiEndpoints.homeAppWorkout);

  Future<Map<String, dynamic>> fetchHomeAppProgress() =>
      _get(ApiEndpoints.homeAppProgress);

  Future<Map<String, dynamic>> postHomeAppProgress(
    Map<String, dynamic> body,
  ) =>
      _post(ApiEndpoints.homeAppProgress, data: body);

  // ── Attendance / notifications (member shell) ─────────────────────

  Future<Map<String, dynamic>> fetchAttendance() =>
      _get(ApiEndpoints.attendanceMy);

  Future<Map<String, dynamic>> createAttendanceQrToken() =>
      _post(ApiEndpoints.attendanceQrToken, data: {});

  Future<Map<String, dynamic>> fetchNotifications() =>
      _get(ApiEndpoints.notifications);

  Future<Map<String, dynamic>> fetchMembership() =>
      _get(ApiEndpoints.membersMembership);

  Future<Map<String, dynamic>> setMembershipAutoRenew(bool autoRenew) =>
      _patch(ApiEndpoints.membersMembership, data: {'auto_renew': autoRenew});

  Future<Map<String, dynamic>> renewMembership() =>
      _post(ApiEndpoints.membersMembershipRenew, data: {});

  Future<Map<String, dynamic>> checkoutMembership({
    required String planCode,
    required String method,
    String? intent,
    String? offerCode,
  }) =>
      _post(ApiEndpoints.membersMembershipCheckout, data: {
        'plan_code': planCode,
        'method': method,
        if (intent != null && intent.isNotEmpty) 'intent': intent,
        if (offerCode != null && offerCode.isNotEmpty) 'offer_code': offerCode,
      });

  Future<Map<String, dynamic>> payMembership({
    required String paymentId,
    bool sandbox = false,
  }) =>
      _post(ApiEndpoints.membersMembershipPay, data: {
        'payment_id': paymentId,
        'sandbox': sandbox,
      });

  Future<Map<String, dynamic>> applyMembershipOffer({
    required String code,
    required String planCode,
    required String intent,
  }) =>
      _post(ApiEndpoints.membersMembershipOffer, data: {
        'code': code,
        'plan_code': planCode,
        'intent': intent,
      });

  Future<Map<String, dynamic>> fetchPartnerGym() =>
      _get(ApiEndpoints.membersPartnerGym);

  Future<Map<String, dynamic>> linkPartnerGym(String? gymId) =>
      _put(ApiEndpoints.membersPartnerGym, data: {'gym_id': gymId});

  Future<void> markNotificationRead(String id) async {
    await _post(ApiEndpoints.notificationRead(id), data: {});
  }
}
