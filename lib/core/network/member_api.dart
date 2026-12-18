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
  }) async {
    try {
      final res = await _api.post<dynamic>(path, data: data);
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

  Future<Map<String, dynamic>> verifyMemberOtp({
    required String phone,
    required String code,
  }) =>
      _post(ApiEndpoints.otpVerify, data: {
        'phone': phone,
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

  Future<Map<String, dynamic>> fetchMemberEntitlements() =>
      _get(ApiEndpoints.entitlements);

  // ── Plans (Pocket Nest: /plans/*) ─────────────────────────────────

  Future<Map<String, dynamic>> generatePlan(Map<String, dynamic> body) {
    if (body.isEmpty) {
      throw ApiFailure(
        'Plan generate requires a non-empty body (goal, plan_type, …).',
        endpoint: ApiEndpoints.plansGenerate,
      );
    }
    return _post(ApiEndpoints.plansGenerate, data: body);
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
    return out;
  }

  Future<Map<String, dynamic>> fetchHomeGymRuntime() =>
      _get(ApiEndpoints.homeGymRuntime);

  Future<Map<String, dynamic>> updateHomeGymRuntime(
    Map<String, dynamic> data,
  ) =>
      _put(ApiEndpoints.homeGymRuntime, data: data);

  Future<void> deleteHomeGymAccount() => _delete(ApiEndpoints.homeGymAccount);

  Future<Map<String, dynamic>> fetchHomeGymContent() =>
      _get(ApiEndpoints.homeGymContent);

  Future<Map<String, dynamic>> fetchHomeGymStats({String range = 'week'}) =>
      _get(ApiEndpoints.stats(range: range));

  Future<Map<String, dynamic>> postHomeGymAvatar(String dataUrl) =>
      _post(ApiEndpoints.homeGymAvatar, data: {'data_url': dataUrl});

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
  ) {
    if (body.isEmpty) {
      throw ApiFailure(
        'Plan verify requires a non-empty body (plan_id / plan).',
        endpoint: ApiEndpoints.homeGymPlansVerify,
      );
    }
    return _post(ApiEndpoints.homeGymPlansVerify, data: body);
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

  Future<void> markNotificationRead(String id) async {
    await _post(ApiEndpoints.notificationRead(id), data: {});
  }
}
