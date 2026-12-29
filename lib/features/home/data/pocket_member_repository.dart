import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/catalog_api.dart';
import '../../../core/network/member_api.dart';
import '../../../core/network/session_api.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../auth/data/mock_auth.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../equipment/data/equipment_ui_rules.dart';
import '../../equipment/data/home_equipment_catalog.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../workout/domain/favourite_rules.dart';
import '../../plan_setup/data/home_profile_options.dart';
import '../../plan_setup/data/medical_copy.dart';
import 'demo_member_data.dart';
import 'plan_generate_payload.dart';

final pocketMemberRepositoryProvider = Provider<PocketMemberRepository>((ref) {
  return PocketMemberRepository(
    api: ref.watch(apiClientProvider),
    memberApi: ref.watch(memberApiProvider),
    sessionApi: ref.watch(sessionApiProvider),
    catalogApi: ref.watch(catalogApiProvider),
  );
});

class PocketMemberRepository {
  PocketMemberRepository({
    required this.api,
    required this.memberApi,
    required this.sessionApi,
    required this.catalogApi,
  });

  final ApiClient api;
  final MemberApi memberApi;
  final SessionApi sessionApi;
  final CatalogApi catalogApi;

  static final _uuidRe = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  Future<bool> _isDemoSession() async {
    final token = await api.tokenStore.readToken();
    return MockAuth.isMockToken(token);
  }

  Future<Map<String, dynamic>> fetchRuntime() async {
    if (await _isDemoSession()) return DemoMemberData.runtime();
    return memberApi.fetchHomeGymRuntime();
  }

  Future<Map<String, dynamic>> fetchStats({String range = 'week'}) async {
    if (await _isDemoSession()) return DemoMemberData.stats(range: range);
    return memberApi.fetchHomeGymStats(range: range);
  }

  Future<Map<String, dynamic>> fetchProgress({String range = 'month'}) async {
    if (await _isDemoSession()) return {'ok': true, 'progress': {'calendar': <dynamic>[]}};
    return memberApi.fetchHomeGymProgress(range: range);
  }

  Future<Map<String, dynamic>> fetchInjuries() async {
    if (await _isDemoSession()) return {'ok': true, 'injuries': <dynamic>[]};
    return memberApi.fetchInjuries();
  }

  Future<Map<String, dynamic>> fetchMedical() async {
    if (await _isDemoSession()) return {'ok': true, 'medical': <dynamic>[], 'consent': true};
    return memberApi.fetchMedical();
  }

  /// Rule 7: I've recovered clears medical problems. Rebuild only if removed muscles change.
  Future<void> recoverMedicalProblems(List<String> beforeMedical) async {
    if (await _isDemoSession()) return;
    var catalog = const <Map<String, dynamic>>[];
    try {
      catalog = await catalogApi.fetchMedical();
    } catch (_) {}
    final beforeRemoved = removedMusclesForMedical(beforeMedical, catalog);
    await memberApi.replaceMembersMedical(
      medicalIds: const [],
      labels: const [],
      consent: true,
    );
    if (beforeRemoved.isEmpty) return;
    try {
      final body = await buildGeneratePayloadFromServer();
      await generateAndVerifyPlan(body);
    } catch (e) {
      throw ApiFailure(
        memberFacingError(
          e,
          'Medical problems were cleared. The current plan was kept because a new plan could not be built.',
        ),
        endpoint: '/plans/generate',
      );
    }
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
    return memberApi.fetchActivePlan();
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

  Future<Map<String, dynamic>> pauseNestSession(String sessionId) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true, 'paused': true};
    return sessionApi.pauseSession(sessionId);
  }

  Future<Map<String, dynamic>> resolveMissDay({
    required int dayIndex,
    required bool shift,
  }) async {
    if (await _isDemoSession()) {
      return {
        'ok': true,
        'demo': true,
        'day_index': dayIndex,
        'status': shift ? 'shifted' : 'absent',
        'shifts_used': shift ? 1 : 0,
      };
    }
    return sessionApi.resolveMiss(dayIndex: dayIndex, shift: shift);
  }

  Future<void> recordCheckIn(String answer) async {
    if (await _isDemoSession()) return;
    await sessionApi.recordCheckIn(answer);
  }

  Future<Map<String, dynamic>> startReturnNestSession({
    bool continuePlan = false,
    bool startLower = false,
  }) async {
    if (await _isDemoSession()) {
      return const {'ok': true, 'demo': true, 'session': null, 'exercises': []};
    }
    return sessionApi.startReturnSession({
      if (continuePlan) 'continue_plan': true,
      if (startLower) 'start_lower': true,
    });
  }

  Future<Map<String, dynamic>> skipNestExercise(
    String sessionId,
    String sessionExerciseId, {
    bool confirmHalf = false,
  }) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.skipExercise(
      sessionId,
      sessionExerciseId,
      confirmHalf: confirmHalf,
    );
  }

  Future<Map<String, dynamic>> fetchSwapOptions(
    String sessionId,
    String sessionExerciseId,
  ) async {
    if (await _isDemoSession()) {
      return {'ok': true, 'items': <Map<String, dynamic>>[], 'demo': true};
    }
    return sessionApi.fetchSwapOptions(sessionId, sessionExerciseId);
  }

  Future<Map<String, dynamic>> swapNestExercise(
    String sessionId,
    String sessionExerciseId, {
    required String reason,
    String? exerciseId,
  }) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.swapExercise(
      sessionId,
      sessionExerciseId,
      reason: reason,
      exerciseId: exerciseId,
    );
  }

  Future<Map<String, dynamic>> redoNestExercise(
    String sessionId,
    String sessionExerciseId,
  ) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return sessionApi.redoExercise(sessionId, sessionExerciseId);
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

  /// Push Plan Setup / signup prefs to Nest before generate.
  Future<void> syncPlanPrefsToNest({
    required Final9Prefs prefs,
    String? trainingPlace,
    List<String>? equipmentItemIds,
  }) async {
    if (await _isDemoSession()) return;

    final place = (trainingPlace ?? await _resolveTrainingPlace()).trim();
    final nestPlace =
        place == 'home' || place == 'none' || place == 'gym' ? place : 'gym';

    await updateProfile({
      'goal': goalApiFromLabel(prefs.goal),
      'session_duration_min': prefs.sessionMinutes,
      'training_place': nestPlace,
      'cardio_extra_on': prefs.cardioEnabled,
      'pro_workout_on': prefs.proWorkoutEnabled,
      'outdoor_cardio_on': prefs.outdoorCardioEnabled,
    });

    final injuryLabels = prefs.injuries
        .where((i) => i.trim().isNotEmpty && i != 'None')
        .toList();
    try {
      await memberApi.replaceMembersInjuries(
        injuryIds: injuryLabels,
        labels: injuryLabels,
      );
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    final medicalLabels = prefs.medicalProblems
        .where((m) => m.trim().isNotEmpty)
        .toList();
    try {
      await memberApi.replaceMembersMedical(
        medicalIds: medicalLabels,
        labels: medicalLabels,
        consent: prefs.medicalConsent,
      );
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    if (equipmentItemIds != null && nestPlace != 'none') {
      final uuids = await resolveNestEquipmentIds(equipmentItemIds);
      await memberApi.replaceMembersEquipment(
        place: nestPlace,
        equipmentItemIds: uuids,
      );
      final saved = await SharedPreferences.getInstance();
      await saved.setStringList('pocket_saved_equipment', uuids);
    }
  }

  /// Map local catalog slugs (e.g. benches_bars_rack__flat_bench) to Nest UUIDs.
  Future<List<String>> resolveNestEquipmentIds(Iterable<String> ids) async {
    await _ensureEquipmentCatalogLoaded();
    final out = <String>{};
    for (final raw in ids) {
      final id = raw.trim();
      if (id.isEmpty) continue;
      if (_uuidRe.hasMatch(id)) {
        out.add(id);
        continue;
      }
      final legacy = resolveCatalogItemId(id);
      final mapped = EquipmentCatalogRegistry.apiIdForLegacy(legacy) ??
          findCatalogItem(legacy)?.id ??
          findCatalogItem(id)?.id;
      if (mapped != null && _uuidRe.hasMatch(mapped)) {
        out.add(mapped);
      }
    }
    return out.toList();
  }

  Future<void> _ensureEquipmentCatalogLoaded() async {
    if (EquipmentCatalogRegistry.activeCategories.isNotEmpty) return;
    final payload = await catalogApi.fetchEquipmentUi();
    final rules = payload['rules'];
    if (rules is Map) {
      EquipmentUiRegistry.replace(
        EquipmentUiRules.fromJson(Map<String, dynamic>.from(rules)),
      );
    }
    final items = payload['items'];
    if (items is List) {
      equipmentCategoriesFromApiRows(
        items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );
      return;
    }
    equipmentCategoriesFromApiRows(await catalogApi.fetchEquipment());
  }

  Future<String> _resolveTrainingPlace() async {
    try {
      final profile = await fetchProfile();
      final nested = profile['member'] ?? profile['profile'] ?? profile;
      if (nested is Map) {
        final p =
            '${nested['training_place'] ?? nested['train_place'] ?? ''}'.trim();
        if (p == 'gym' || p == 'home' || p == 'none') return p;
      }
    } catch (_) {}
    return 'gym';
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
    Map<String, dynamic>? profile,
    Map<String, dynamic>? runtime,
    Map<String, dynamic>? customPlan,
  }) async {
    var resolvedProfile = profile ?? const <String, dynamic>{};
    var resolvedRuntime = runtime ?? const <String, dynamic>{};
    if (resolvedProfile.isEmpty) {
      try {
        resolvedProfile = await fetchProfile();
      } catch (_) {}
    }
    if (resolvedRuntime.isEmpty) {
      try {
        resolvedRuntime = await fetchRuntime();
      } catch (_) {}
    }
    Map<String, dynamic>? resolvedCustom = customPlan;
    final effectivePrefs =
        prefs ??
        (resolvedRuntime.isNotEmpty
            ? Final9Prefs.fromRuntimePayload(resolvedRuntime)
            : await Final9PrefsStore(this).load());
    final favourites = <String>[];
    final favouriteDetails = <String, FavouriteSlot>{};
    try {
      final fav = await memberApi.fetchFavourites();
      final items = fav['items'] ?? fav['favourites'];
      if (items is List) {
        for (final row in items.whereType<Map>()) {
          final map = Map<String, dynamic>.from(row);
          final name = '${map['name'] ?? ''}'.trim();
          if (name.isEmpty) continue;
          favourites.add(name);
          favouriteDetails[name] = FavouriteSlot(
            name: name,
            muscle: '${map['main_muscle_code'] ?? map['muscle'] ?? ''}',
            type: '${map['exercise_type'] ?? map['type'] ?? 'equipment'}',
            exerciseId: '${map['exercise_id'] ?? ''}'.trim(),
            imageUrl: '${map['image_url'] ?? ''}'.trim(),
          );
        }
      }
    } catch (_) {}
    final ui = PocketUiState(
      favourites: favourites,
      favouriteDetails: favouriteDetails,
    );
    if (effectivePrefs.planType == 'custom' && resolvedCustom == null) {
      resolvedCustom = await _loadActiveCustomPlan();
    }
    return buildPlanGeneratePayload(
      profile: resolvedProfile,
      prefs: effectivePrefs,
      runtime: resolvedRuntime,
      favourites: ui.favourites,
      customPlan: resolvedCustom,
    );
  }

  /// Designed custom plan with `active == true`. No latest-row fallback.
  Future<Map<String, dynamic>?> _loadActiveCustomPlan() async {
    try {
      final res = await memberApi.fetchCustomPlans();
      final list = res['items'] ?? res['plans'];
      if (list is List) {
        for (final item in list.whereType<Map>()) {
          final map = normalizeCustomPlanMap(item);
          if (map['active'] == true && customPlanIsDesigned(map)) {
            return map;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Public read for Plan Setup / ready-screen gates.
  Future<Map<String, dynamic>?> loadActiveCustomPlan() =>
      _loadActiveCustomPlan();

  /// Saved design for one Custom area (`full_body` / `upper_body` / `lower_body`).
  Future<Map<String, dynamic>?> loadCustomPlanForArea(String area) async {
    final wanted = area.trim().toLowerCase();
    if (wanted.isEmpty) return null;
    try {
      final res = await memberApi.fetchCustomPlans();
      final list = res['items'] ?? res['plans'];
      if (list is List) {
        for (final item in list.whereType<Map>()) {
          final map = normalizeCustomPlanMap(item);
          final rowArea =
              '${map['custom_area'] ?? map['area'] ?? ''}'.trim().toLowerCase();
          if (rowArea == wanted && customPlanIsDesigned(map)) {
            return map;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Persist Custom consent on Nest so generate can see `custom_consent`.
  Future<void> saveCustomConsent(Map<String, dynamic> plan) async {
    if (await _isDemoSession()) return;
    final days = plan['custom_days'];
    if (days is! List || days.length < 3) {
      throw ApiFailure(
        'Custom Plan needs 3–7 workout days with muscle picks.',
        endpoint: '/members/me/custom-plans',
        statusCode: 400,
      );
    }
    final area = '${plan['custom_area'] ?? plan['area'] ?? 'full_body'}'.trim();
    await memberApi.putCustomPlan({
      'area': area.isEmpty ? 'full_body' : area,
      'days_per_week': days.length,
      'name': '${plan['name'] ?? 'Full Body'}',
      'active': true,
      'consent': true,
      'custom_days': days,
    });
  }

  Future<Map<String, dynamic>> verifyPlan(Map<String, dynamic> body) async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return memberApi.verifyHomeGymPlan(body);
  }

  /// Generate, then confirm the active plan from Nest.
  Future<Map<String, dynamic>> generateAndVerifyPlan([
    Map<String, dynamic>? body,
  ]) async {
    final generated = await generatePlan(body);
    if (await _isDemoSession()) return generated;
    final active = await memberApi.fetchActivePlan();
    final days = active['days'] ?? active['plan']?['days'];
    final plan = active['plan'];
    final hasPlan = (plan is Map && plan.isNotEmpty) ||
        (days is List && days.isNotEmpty);
    if (!hasPlan) {
      throw ApiFailure(
        'Plan generate returned but no active plan was found. Try again.',
        endpoint: '/plans/active',
      );
    }
    return generated;
  }

  Future<Map<String, dynamic>> fetchEquipment({String? place}) async {
    if (await _isDemoSession()) return DemoMemberData.equipment();
    return memberApi.fetchHomeGymEquipment(place: place);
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

  int lastExercisesChanged = 0;

  Future<int> replaceEquipment(
    List<Map<String, dynamic>> rows, {
    String? place,
  }) async {
    if (await _isDemoSession()) return 0;
    // Nest Hybrid path: PUT /members/me/equipment with UUIDs.
    final ids = <String>[];
    for (final row in rows) {
      final id =
          '${row['equipment_item_id'] ?? row['id'] ?? row['equipmentId'] ?? ''}'
              .trim();
      if (id.isNotEmpty) ids.add(id);
    }
    var nestPlace = (place ?? '').trim();
    if (nestPlace != 'gym' && nestPlace != 'home' && nestPlace != 'none') {
      nestPlace = await _resolveTrainingPlace();
    }
    if (ids.isNotEmpty || nestPlace == 'gym' || nestPlace == 'home' || nestPlace == 'none') {
      final uuids =
          ids.isEmpty ? const <String>[] : await resolveNestEquipmentIds(ids);
      final saved = await memberApi.replaceMembersEquipment(
        place: nestPlace == 'none' ? 'none' : nestPlace,
        equipmentItemIds: nestPlace == 'none' ? const <String>[] : uuids,
      );
      lastExercisesChanged = saved['exercises_changed'] is num
          ? (saved['exercises_changed'] as num).toInt()
          : 0;
      return lastExercisesChanged;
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
    return 0;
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

  Future<Map<String, dynamic>> fetchMemberSettings() async {
    if (await _isDemoSession()) {
      return {
        'ok': true,
        'settings': {'reminders_on': false},
      };
    }
    return memberApi.fetchMemberSettings();
  }

  Future<Map<String, dynamic>> putMemberSettings(
    Map<String, dynamic> data,
  ) async {
    if (await _isDemoSession()) return {'ok': true, 'settings': data};
    return memberApi.putMemberSettings(data);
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
    return memberApi.updateHomeGymRuntime(data);
  }

  Future<Map<String, dynamic>> deleteAccount({String code = '123456'}) async {
    if (await _isDemoSession()) {
      return {
        'ok': true,
        'deletion_scheduled_at': DateTime.now()
            .add(const Duration(days: 30))
            .toIso8601String(),
      };
    }
    return memberApi.deleteAccountWithOtp(code);
  }

  Future<Map<String, dynamic>> restoreAccount() async {
    if (await _isDemoSession()) return {'ok': true, 'demo': true};
    return memberApi.restoreAccount();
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

/// True when today's session belongs to the currently active plan.
/// After Plan Setup generates a new plan, a completed session from the
/// archived plan must not keep showing the previous exercises.
bool sessionMatchesActivePlan(
  Map<String, dynamic>? session,
  String? activePlanId,
) {
  if (session == null) return false;
  final sessionPlanId = '${session['plan_id'] ?? ''}'.trim();
  final planId = (activePlanId ?? '').trim();
  if (planId.isEmpty || sessionPlanId.isEmpty) return true;
  if (sessionPlanId == planId) return true;
  final status = '${session['status'] ?? ''}'.toLowerCase();
  return status == 'completed' || status == 'closed';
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
    final idx = day['day_index'];
    if (idx != null) {
      day['name'] = 'Day $idx';
    }
  }
  return day;
}

Map<String, dynamic> _normalizeExerciseRow(Map raw) {
  final ex = Map<String, dynamic>.from(raw);

  // Session rows nest catalog / plan_exercise; plan rows are flat.
  final catalog = ex['catalog'];
  final planEx = ex['plan_exercise'];
  final catalogMap = catalog is Map ? Map<String, dynamic>.from(catalog) : null;
  final planExMap = planEx is Map ? Map<String, dynamic>.from(planEx) : null;

  final name = '${ex['name'] ?? ex['exercise_name'] ?? ex['title'] ?? catalogMap?['name'] ?? planExMap?['exercise_name'] ?? planExMap?['name'] ?? ''}'
      .trim();
  if (name.isNotEmpty) ex['name'] = name;

  if (ex['sets'] == null) {
    ex['sets'] = ex['plan_sets'] ?? planExMap?['sets'];
  }

  final repsMin = ex['reps_min'] ?? planExMap?['reps_min'];
  final repsMax = ex['reps_max'] ?? ex['plan_reps_max'] ?? planExMap?['reps_max'];
  if (ex['reps'] == null && (repsMin != null || repsMax != null)) {
    if (repsMin != null && repsMax != null && '$repsMin' != '$repsMax') {
      ex['reps'] = '$repsMin-$repsMax';
    } else {
      ex['reps'] = '${repsMin ?? repsMax}';
    }
  }

  final block = ex['block'] ?? ex['plan_block'] ?? planExMap?['block'];
  if (block != null) {
    ex['block'] = block;
    ex['category'] ??= block;
  }

  if (ex['exercise_id'] == null) {
    ex['exercise_id'] = catalogMap?['id'] ?? planExMap?['exercise_id'] ?? ex['plan_exercise_id'];
  }
  if (ex['type'] == null && catalogMap?['exercise_type'] != null) {
    ex['type'] = catalogMap!['exercise_type'];
  }
  if (ex['muscle'] == null) {
    ex['muscle'] = catalogMap?['main_muscle_code'] ??
        planExMap?['target_sub_muscle_code'] ??
        ex['main_muscle_code'];
  }

  final imageUrl = '${ex['image_url'] ?? catalogMap?['image_url'] ?? planExMap?['image_url'] ?? ''}'
      .trim();
  if (imageUrl.isNotEmpty) ex['image_url'] = imageUrl;

  if (ex['planned_seconds'] == null) {
    ex['planned_seconds'] =
        ex['plan_planned_seconds'] ?? planExMap?['planned_seconds'];
  }
  if (ex['sec_per_rep'] == null) {
    ex['sec_per_rep'] =
        ex['plan_sec_per_rep'] ?? planExMap?['sec_per_rep'];
  }
  if (ex['hold_set_seconds'] == null) {
    ex['hold_set_seconds'] =
        ex['plan_hold_set_seconds'] ?? planExMap?['hold_set_seconds'];
  }
  for (final key in ['primary_muscles', 'secondary_muscles', 'third_muscles']) {
    if (ex[key] == null) {
      ex[key] = planExMap?[key] ?? catalogMap?[key];
    }
  }
  if (ex['figure_url'] == null) {
    ex['figure_url'] = catalogMap?['figure_url'] ?? planExMap?['figure_url'];
  }
  if (ex['kcal'] == null) {
    ex['kcal'] = planExMap?['kcal'] ?? catalogMap?['kcal'];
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
    final idx = dayIndex ?? pickWorkoutDayIndex(days);
    final clamped = idx.clamp(0, days.length - 1);
    final day = days[clamped];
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

/// Nest due-day: next non-rest by `plan_workout_days_done`, else first day with exercises.
int pickWorkoutDayIndex(
  List<Map<String, dynamic>> days, {
  int? planWorkoutDaysDone,
}) {
  if (days.isEmpty) return 0;
  final due = _nestDueDayIndex(days, planWorkoutDaysDone ?? 0);
  if (due != null) return due;
  final weekdayIdx = (DateTime.now().weekday - 1) % days.length;
  if (_dayHasExercises(days[weekdayIdx])) return weekdayIdx;
  for (var i = 0; i < days.length; i++) {
    if (_dayHasExercises(days[i])) return i;
  }
  return weekdayIdx;
}

/// Mirrors Nest `resolveDueDay`: cycle non-rest days by plan_workout_days_done.
int? _nestDueDayIndex(List<Map<String, dynamic>> days, int planWorkoutDaysDone) {
  final workoutIdxs = <int>[];
  for (var i = 0; i < days.length; i++) {
    if (!planDayIsRest(days[i]) && _dayHasExercises(days[i])) {
      workoutIdxs.add(i);
    }
  }
  if (workoutIdxs.isEmpty) return null;
  final done = planWorkoutDaysDone < 0 ? 0 : planWorkoutDaysDone;
  return workoutIdxs[done % workoutIdxs.length];
}

bool _dayHasExercises(Map<String, dynamic> day) {
  if (day['is_rest'] == true) return false;
  final kind = '${day['session_kind'] ?? day['kind'] ?? ''}'.toLowerCase();
  if (kind.contains('rest')) return false;
  final ex = day['exercises'] ?? day['moves'] ?? day['items'];
  return ex is List && ex.isNotEmpty;
}

bool planDayIsRest(Map<String, dynamic>? day) {
  if (day == null) return false;
  if (day['is_rest'] == true) return true;
  final kind = '${day['session_kind'] ?? day['kind'] ?? ''}'.toLowerCase();
  if (kind.contains('rest')) return true;
  final name = '${day['name'] ?? day['title'] ?? ''}'.toLowerCase();
  if (name.contains('rest')) return true;
  return !_dayHasExercises(day);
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
