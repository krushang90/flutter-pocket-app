import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/network/session_api.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../auth/data/mock_auth.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import 'demo_member_data.dart';
import 'plan_generate_payload.dart';

final pocketMemberRepositoryProvider = Provider<PocketMemberRepository>((ref) {
  return PocketMemberRepository(
    api: ref.watch(apiClientProvider),
    memberApi: ref.watch(memberApiProvider),
    sessionApi: ref.watch(sessionApiProvider),
  );
});

class PocketMemberRepository {
  PocketMemberRepository({
    required this.api,
    required this.memberApi,
    required this.sessionApi,
  });

  final ApiClient api;
  final MemberApi memberApi;
  final SessionApi sessionApi;

  Future<bool> _isDemoSession() async {
    final token = await api.tokenStore.readToken();
    return MockAuth.isMockToken(token);
  }

  Future<Map<String, dynamic>> fetchRuntime() async {
    if (await _isDemoSession()) return DemoMemberData.runtime();
    try {
      return await memberApi.fetchHomeGymRuntime();
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return _runtimeFromProfile();
    }
  }

  Future<Map<String, dynamic>> _runtimeFromProfile() async {
    final profile = await fetchProfile();
    final nested = profile['profile'];
    final map = nested is Map
        ? Map<String, dynamic>.from(nested)
        : profile;
    final pocket = map['pocket_runtime'];
    return {
      'runtime': pocket is Map
          ? Map<String, dynamic>.from(pocket)
          : <String, dynamic>{},
    };
  }

  Future<Map<String, dynamic>> fetchStats({String range = 'week'}) async {
    if (await _isDemoSession()) return DemoMemberData.stats(range: range);
    return memberApi.fetchHomeGymStats(range: range);
  }

  Future<Map<String, dynamic>> fetchProfile() async {
    if (await _isDemoSession()) return _demoProfile();
    return memberApi.fetchHomeGymProfile();
  }

  Future<Map<String, dynamic>> _demoProfile() async {
    final base = DemoMemberData.profile();
    final nested = Map<String, dynamic>.from(base['profile'] as Map);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('pocket_mock_profile');
    if (raw != null && raw.isNotEmpty) {
      final saved = jsonDecode(raw);
      if (saved is Map) nested.addAll(Map<String, dynamic>.from(saved));
    }
    return {'profile': nested};
  }

  Future<Map<String, dynamic>> fetchPlans() async {
    if (await _isDemoSession()) return DemoMemberData.plans();
    try {
      return await memberApi.fetchActivePlan();
    } on ApiFailure catch (e) {
      if (e.statusCode == 404) {
        try {
          return await memberApi.fetchHomeGymPlans();
        } on ApiFailure catch (e2) {
          if (e2.statusCode == 404) return memberApi.fetchHomeAppPlans();
          rethrow;
        }
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchTodaySession() async {
    if (await _isDemoSession()) {
      return const {'session': null, 'exercises': <dynamic>[]};
    }
    return sessionApi.fetchTodaySession();
  }

  Future<Map<String, dynamic>> fetchWeekSessions() async {
    if (await _isDemoSession()) {
      return const {'ok': true, 'days': <dynamic>[]};
    }
    return sessionApi.fetchWeekSessions();
  }

  Future<Map<String, dynamic>> startNestSession([
    Map<String, dynamic>? body,
  ]) async {
    if (await _isDemoSession()) {
      return const {'ok': true, 'demo': true, 'session': null, 'exercises': []};
    }
    return sessionApi.startSession(body);
  }

  Future<Map<String, dynamic>> completeNestSession(String sessionId) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.completeSession(sessionId);
  }

  Future<Map<String, dynamic>> skipNestExercise(
    String sessionId,
    String sessionExerciseId,
  ) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.skipExercise(sessionId, sessionExerciseId);
  }

  Future<Map<String, dynamic>> swapNestExercise(
    String sessionId,
    String sessionExerciseId, {
    required String reason,
  }) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.swapExercise(
      sessionId,
      sessionExerciseId,
      reason: reason,
    );
  }

  Future<Map<String, dynamic>> logNestSets(
    String sessionId,
    String sessionExerciseId, {
    required List<Map<String, dynamic>> sets,
    String? outcome,
  }) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.logSet(
      sessionId,
      sessionExerciseId,
      sets: sets,
      outcome: outcome,
    );
  }

  /// Live JWT → Final9. Demo token uses fixtures (OTP mock only).
  Future<Map<String, dynamic>> generatePlan([Map<String, dynamic>? body]) async {
    if (await _isDemoSession()) return DemoMemberData.plans();
    final payload = (body != null && body.isNotEmpty)
        ? body
        : await buildGeneratePayloadFromServer();
    return memberApi.generateHomeGymPlan(payload);
  }

  Future<Map<String, dynamic>> buildGeneratePayloadFromServer({
    Final9Prefs? prefs,
  }) async {
    Map<String, dynamic> profile = {};
    Map<String, dynamic> runtime = {};
    try {
      profile = await fetchProfile();
    } catch (_) {}
    try {
      runtime = await fetchRuntime();
    } catch (_) {}
    final ui = await PocketUiStore().load();
    return buildPlanGeneratePayload(
      profile: profile,
      prefs: prefs,
      runtime: runtime,
      favourites: ui.favourites,
    );
  }

  Future<Map<String, dynamic>> verifyPlan(Map<String, dynamic> body) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return memberApi.verifyHomeGymPlan(body);
  }

  /// Generate then verify. Verify 404 (route not on Vercel yet) is soft-OK.
  Future<Map<String, dynamic>> generateAndVerifyPlan([
    Map<String, dynamic>? body,
  ]) async {
    final generated = await generatePlan(body);
    if (await _isDemoSession()) return generated;
    final verifyBody = buildPlanVerifyPayload(generated);
    try {
      await verifyPlan(verifyBody);
    } on ApiFailure catch (e) {
      if (e.statusCode == 404) return generated;
      rethrow;
    }
    return generated;
  }

  Future<Map<String, dynamic>> fetchEquipment() async {
    if (await _isDemoSession()) return DemoMemberData.equipment();
    return memberApi.fetchHomeGymEquipment();
  }

  Future<void> addEquipment({
    required String name,
    String category = 'general',
    String? notes,
  }) async {
    if (await _isDemoSession()) return;
    await memberApi.addHomeGymEquipment({
      'name': name,
      'category': category,
      'notes': notes,
    });
  }

  Future<void> deleteEquipment(String id) async {
    if (await _isDemoSession()) return;
    await memberApi.deleteHomeGymEquipment(id);
  }

  Future<void> replaceEquipment(List<Map<String, dynamic>> rows) async {
    if (await _isDemoSession()) return;
    // Nest Hybrid path: PUT /members/me/equipment with UUIDs.
    final ids = <String>[];
    for (final row in rows) {
      final id =
          '${row['equipment_item_id'] ?? row['id'] ?? row['equipmentId'] ?? ''}'
              .trim();
      if (id.isNotEmpty) ids.add(id);
    }
    if (ids.isNotEmpty) {
      String place = 'home';
      try {
        final profile = await fetchProfile();
        final nested = profile['member'] ?? profile['profile'] ?? profile;
        if (nested is Map) {
          final p = '${nested['training_place'] ?? ''}'.trim();
          if (p == 'gym' || p == 'home' || p == 'none') place = p;
        }
      } catch (_) {}
      await memberApi.replaceMembersEquipment(
        place: place,
        equipmentItemIds: ids.toSet().toList(),
      );
      return;
    }
    // Legacy name-only fallback (home-gym) — may 404 on Nest.
    final current = await fetchEquipment();
    final list = current['equipment'];
    if (list is List) {
      for (final raw in list.whereType<Map>()) {
        final id = raw['id']?.toString();
        if (id != null && id.isNotEmpty) {
          await deleteEquipment(id);
        }
      }
    }
    for (final row in rows) {
      final name = '${row['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      await addEquipment(
        name: name,
        category: '${row['category'] ?? 'other'}',
        notes: row['notes']?.toString(),
      );
    }
  }

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    if (await _isDemoSession()) {
      final current = await _demoProfile();
      final nested = Map<String, dynamic>.from(current['profile'] as Map)..addAll(data);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pocket_mock_profile', jsonEncode(nested));
      return {'profile': nested};
    }
    return memberApi.updateHomeGymProfile(data);
  }

  Future<String?> uploadAvatarDataUrl(String dataUrl) async {
    if (await _isDemoSession()) return null;
    final res = await memberApi.postHomeGymAvatar(dataUrl);
    return res['avatar_url']?.toString();
  }

  Future<Map<String, dynamic>> fetchNotifications() async {
    if (await _isDemoSession()) return DemoMemberData.notifications();
    return memberApi.fetchNotifications();
  }

  Future<void> markNotificationRead(String id) async {
    if (await _isDemoSession()) return;
    await memberApi.markNotificationRead(id);
  }

  Future<Map<String, dynamic>> fetchAttendance() async {
    if (await _isDemoSession()) return DemoMemberData.attendance();
    return memberApi.fetchAttendance();
  }

  Future<Map<String, dynamic>> createAttendanceQr() async {
    if (await _isDemoSession()) return DemoMemberData.attendanceQr();
    return memberApi.createAttendanceQrToken();
  }

  Future<Map<String, dynamic>> fetchEntitlements() async {
    if (await _isDemoSession()) {
      return {'has_active_home_subscription': true, 'demo': true};
    }
    return memberApi.fetchMemberEntitlements();
  }

  Future<Map<String, dynamic>> fetchMemberMe() async {
    if (await _isDemoSession()) return _demoProfile();
    try {
      final res = await api.get<dynamic>(ApiEndpoints.membersMe);
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.membersMe);
    }
  }

  Future<Map<String, dynamic>> fetchHomeAppPlans() async {
    if (await _isDemoSession()) return DemoMemberData.billingPlans();
    return memberApi.fetchHomeAppPlans();
  }

  Future<Map<String, dynamic>> fetchHomeAppWorkout() async {
    if (await _isDemoSession()) return DemoMemberData.plans();
    // Prefer Nest today session over legacy home-app workout.
    try {
      return await sessionApi.fetchTodaySession();
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      return memberApi.fetchHomeAppWorkout();
    }
  }

  Future<Map<String, dynamic>> subscribeHomeGym(String planCode) async {
    if (await _isDemoSession()) {
      return {'ok': true, 'plan_code': planCode, 'demo': true};
    }
    return memberApi.subscribeHomeGym(planCode);
  }

  Future<Map<String, dynamic>> updateRuntime(Map<String, dynamic> data) async {
    if (await _isDemoSession()) return DemoMemberData.runtime();
    try {
      return await memberApi.updateHomeGymRuntime(data);
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
      final current = await _runtimeFromProfile();
      final runtime = current['runtime'] is Map
          ? Map<String, dynamic>.from(current['runtime'] as Map)
          : <String, dynamic>{};
      final next = {...runtime, ...data};
      await memberApi.updateHomeGymProfile({'pocket_runtime': next});
      return {'runtime': next};
    }
  }

  Future<void> deleteAccount() async {
    if (await _isDemoSession()) return;
    await memberApi.deleteHomeGymAccount();
  }

  Future<Map<String, dynamic>> postPushToken(String token) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return memberApi.postHomeGymPushToken(token);
  }

  Future<Map<String, dynamic>> fetchContent() async {
    if (await _isDemoSession()) return {'content': <String, dynamic>{}};
    return memberApi.fetchHomeGymContent();
  }

  Future<void> postWorkoutProgress(Map<String, dynamic> body) async {
    if (await _isDemoSession()) return;
    try {
      await memberApi.postHomeAppProgress(body);
      return;
    } catch (_) {}
    try {
      await api.post(ApiEndpoints.membersProgress, data: body);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.membersProgress);
    }
  }
}

/// Helpers to parse flexible API plan shapes (Nest `/plans/active` + legacy).
Map<String, dynamic>? extractPlanMap(Map<String, dynamic> runtimeOrPlans) {
  final runtime = runtimeOrPlans['runtime'];
  dynamic plan = runtimeOrPlans['plan'] ??
      runtimeOrPlans['plans'] ??
      (runtime is Map ? runtime['plan_snapshot'] ?? runtime['plan_cache'] : null);

  if (plan is Map && plan['plan'] != null) plan = plan['plan'];
  if (plan is List && plan.isNotEmpty) {
    plan = plan.firstWhere(
      (item) => item is Map,
      orElse: () => plan.first,
    );
  }
  return plan is Map ? Map<String, dynamic>.from(plan) : null;
}

List<Map<String, dynamic>> extractPlanDays(Map<String, dynamic> runtimeOrPlans) {
  // Nest getActive: `{ plan, days: [...] }` at top level.
  final topDays = runtimeOrPlans['days'];
  if (topDays is List && topDays.isNotEmpty) {
    return topDays
        .whereType<Map>()
        .map(_normalizePlanDay)
        .toList();
  }

  final plan = extractPlanMap(runtimeOrPlans);
  if (plan == null) return const [];
  final days = plan['days'] ?? plan['workouts'] ?? plan['sessions'];
  if (days is! List) return const [];
  return days
      .whereType<Map>()
      .map(_normalizePlanDay)
      .toList();
}

Map<String, dynamic> _normalizePlanDay(Map raw) {
  final day = Map<String, dynamic>.from(raw);
  final nestedEx = day['workout_plan_exercises'] ?? day['exercises'];
  if (nestedEx is List) {
    day['exercises'] = [
      for (final row in nestedEx.whereType<Map>()) _normalizeExerciseRow(row),
    ];
  }
  final name = '${day['name'] ?? day['title'] ?? ''}'.trim();
  if (name.isEmpty) {
    final kind = '${day['session_kind'] ?? ''}'.trim();
    final idx = day['day_index'];
    if (kind.isNotEmpty) {
      day['name'] = idx != null ? 'Day $idx · $kind' : kind;
    } else if (idx != null) {
      day['name'] = 'Day $idx';
    }
  }
  return day;
}

Map<String, dynamic> _normalizeExerciseRow(Map raw) {
  final ex = Map<String, dynamic>.from(raw);
  final name = '${ex['name'] ?? ex['exercise_name'] ?? ex['title'] ?? ''}'.trim();
  if (name.isNotEmpty) ex['name'] = name;
  final repsMin = ex['reps_min'];
  final repsMax = ex['reps_max'];
  if (ex['reps'] == null && (repsMin != null || repsMax != null)) {
    if (repsMin != null && repsMax != null && '$repsMin' != '$repsMax') {
      ex['reps'] = '$repsMin-$repsMax';
    } else {
      ex['reps'] = '${repsMin ?? repsMax}';
    }
  }
  if (ex['category'] == null && ex['block'] != null) {
    ex['category'] = ex['block'];
  }
  return ex;
}

List<Map<String, dynamic>> extractExercises(
  Map<String, dynamic> runtimeOrPlans, {
  int? dayIndex,
}) {
  // Prefer live session payload when present (`GET /sessions/today`).
  final session = runtimeOrPlans['session'];
  if (session is Map) {
    final sessionEx = session['exercises'] ??
        session['workout_session_exercises'] ??
        runtimeOrPlans['exercises'];
    if (sessionEx is List && sessionEx.isNotEmpty) {
      return sessionEx
          .whereType<Map>()
          .map(_normalizeExerciseRow)
          .toList();
    }
  }
  final topEx = runtimeOrPlans['exercises'];
  if (topEx is List &&
      topEx.isNotEmpty &&
      runtimeOrPlans.containsKey('session')) {
    return topEx.whereType<Map>().map(_normalizeExerciseRow).toList();
  }

  final plan = extractPlanMap(runtimeOrPlans);
  final days = extractPlanDays(runtimeOrPlans);
  if (days.isNotEmpty) {
    final idx = (dayIndex ?? _todayPlanDayIndex(days.length))
        .clamp(0, days.length - 1);
    final day = days[idx];
    final ex = day['exercises'] ?? day['moves'] ?? day['items'];
    if (ex is List) {
      return ex
          .whereType<Map>()
          .map(_normalizeExerciseRow)
          .toList();
    }
  }

  if (plan == null) return const [];
  final exercises = plan['exercises'] ?? plan['moves'];
  if (exercises is List) {
    return exercises
        .whereType<Map>()
        .map(_normalizeExerciseRow)
        .toList();
  }
  return const [];
}

int _todayPlanDayIndex(int dayCount) {
  if (dayCount <= 0) return 0;
  final weekday = DateTime.now().weekday;
  return (weekday - 1) % dayCount;
}

int streakFromStats(Map<String, dynamic>? stats) {
  if (stats == null) return 0;
  final nested = stats['stats'];
  final source = nested is Map ? Map<String, dynamic>.from(nested) : stats;
  for (final key in const [
    'streak',
    'current_streak',
    'workout_streak',
    'day_streak',
  ]) {
    final value = source[key];
    final n = value is int ? value : int.tryParse('$value');
    if (n != null) return n;
  }
  return 0;
}

List<double> weekBarsFromStats(Map<String, dynamic>? stats) {
  if (stats == null) return List<double>.filled(7, 0);
  final nested = stats['stats'];
  final source = nested is Map ? Map<String, dynamic>.from(nested) : stats;
  final raw = source['week_activity'] ??
      source['daily_calories'] ??
      source['week_days'] ??
      source['activity'];
  if (raw is List) {
    final bars = raw
        .map((e) {
          if (e is num) return e.toDouble();
          if (e is Map) {
            final v = e['calories'] ?? e['value'] ?? e['sessions'] ?? 0;
            return (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0;
          }
          return double.tryParse('$e') ?? 0;
        })
        .toList();
    if (bars.length >= 7) return bars.take(7).toList();
    return [...bars, ...List<double>.filled(7 - bars.length, 0)];
  }
  return List<double>.filled(7, 0);
}

String exerciseTitle(Map<String, dynamic> ex) {
  return '${ex['name'] ?? ex['title'] ?? ex['exercise_name'] ?? 'Exercise'}';
}
