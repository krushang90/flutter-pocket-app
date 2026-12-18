import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/storage/onboarding_store.dart';
import '../../auth/domain/auth_models.dart';
import '../../home/data/plan_generate_payload.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';

final onboardingRepositoryProvider = Provider<OnboardingRepository>((ref) {
  return OnboardingRepository(
    memberApi: ref.watch(memberApiProvider),
    gates: ref.watch(onboardingStoreProvider),
  );
});

class OnboardingRepository {
  OnboardingRepository({
    required this.memberApi,
    required this.gates,
  });

  final MemberApi memberApi;
  final OnboardingStore gates;

  Future<bool> isProfileComplete() async {
    try {
      final data = await memberApi.fetchHomeGymProfile();
      final nested = data['member'] ?? data['profile'];
      final profile = nested is Map
          ? Map<String, dynamic>.from(nested)
          : data;
      if (profile['onboarding_complete'] == true) return true;
      // Nest members: goal + display_name (or training_place) means signup done.
      final name =
          '${profile['display_name'] ?? profile['full_name'] ?? profile['name'] ?? ''}'
              .trim();
      final goal = '${profile['goal'] ?? ''}'.trim();
      if (name.isNotEmpty && goal.isNotEmpty) return true;
      final city = '${profile['city'] ?? ''}'.trim();
      final area = '${profile['area'] ?? ''}'.trim();
      if (city.isEmpty && area.isEmpty) {
        return name.isNotEmpty;
      }
      return city.isNotEmpty && area.isNotEmpty;
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/members/me');
    }
  }

  /// Prefer server runtime flags when present; local SharedPreferences is cache.
  Future<void> syncRuntimeGates(String phone) async {
    try {
      final data = await memberApi.fetchHomeGymRuntime();
      final runtime = data['runtime'];
      if (runtime is! Map) return;
      if (runtime.containsKey('equip_setup_complete')) {
        await gates.setEquipmentDone(
          phone,
          value: runtime['equip_setup_complete'] == true,
        );
      }
      if (runtime.containsKey('plan_generation_complete')) {
        await gates.setPlanDone(
          phone,
          value: runtime['plan_generation_complete'] == true,
        );
      }
    } catch (_) {
      // Runtime optional — keep local gates when route missing on Vercel.
    }
  }

  /// PDF flow: unfinished profile stays in signup; otherwise plan, then home.
  Future<AuthStatus> resolveGate(String phone) async {
    final complete = await isProfileComplete();
    if (!complete) return AuthStatus.needsSignup;

    await syncRuntimeGates(phone);
    await gates.setSignupDone(phone);

    if (!await gates.isPlanDone(phone)) {
      return AuthStatus.needsPlanGeneration;
    }
    return AuthStatus.authenticated;
  }

  Future<void> selectPocketProduct(String phone) =>
      gates.setProductSelected(phone);

  Future<void> submitHomeOnboarding(HomeOnboardingPayload payload) async {
    try {
      await memberApi.updateHomeGymProfile(payload.toApiJson());
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/home-gym/profile');
    }
  }

  Future<void> skipOrCompleteEquipment(String phone) async {
    await gates.setEquipmentDone(phone);
    try {
      await memberApi.updateHomeGymRuntime({'equip_setup_complete': true});
    } catch (_) {
      // Local gate still set; backend sync best-effort.
    }
  }

  Future<void> completePlanGeneration(
    String phone, {
    Final9Prefs? prefs,
  }) async {
    Map<String, dynamic> profile = {};
    Map<String, dynamic> runtime = {};
    try {
      profile = await memberApi.fetchHomeGymProfile();
    } catch (_) {
      // Profile optional for payload defaults.
    }
    try {
      runtime = await memberApi.fetchHomeGymRuntime();
    } catch (_) {
      final nested = profile['member'] ?? profile['profile'];
      final map = nested is Map
          ? Map<String, dynamic>.from(nested)
          : profile;
      runtime = {
        'runtime': map['pocket_runtime'] is Map
            ? Map<String, dynamic>.from(map['pocket_runtime'] as Map)
            : <String, dynamic>{},
      };
    }
    final effectivePrefs = prefs ?? await Final9PrefsStore().load();
    // Best-effort prefs sync (injuries/medical/goal) before first plan.
    try {
      await memberApi.updateHomeGymProfile({
        'goal': goalApiFromLabel(effectivePrefs.goal),
        'session_duration_min': effectivePrefs.sessionMinutes,
        'cardio_extra_on': effectivePrefs.cardioEnabled,
        'pro_workout_on': effectivePrefs.proWorkoutEnabled,
      });
      final injuryLabels = effectivePrefs.injuries
          .where((i) => i.trim().isNotEmpty && i != 'None')
          .toList();
      await memberApi.replaceMembersInjuries(
        injuryIds: injuryLabels,
        labels: injuryLabels,
      );
      final medicalLabels = effectivePrefs.medicalProblems
          .where((m) => m.trim().isNotEmpty)
          .toList();
      await memberApi.replaceMembersMedical(
        medicalIds: medicalLabels,
        labels: medicalLabels,
        consent: effectivePrefs.medicalConsent,
      );
    } catch (_) {}
    var body = buildPlanGeneratePayload(
      profile: profile,
      prefs: effectivePrefs,
      runtime: runtime,
    );
    late Map<String, dynamic> generated;
    try {
      generated = await memberApi.generateHomeGymPlan(body);
    } catch (_) {
      body = {...body, 'plan_type': 'full_body'};
      try {
        generated = await memberApi.generateHomeGymPlan(body);
      } catch (e2) {
        throw mapDioToApiFailure(e2, endpoint: '/plans/generate');
      }
    }
    try {
      await memberApi.verifyHomeGymPlan(buildPlanVerifyPayload(generated));
    } on ApiFailure catch (e) {
      if (e.statusCode != 404) rethrow;
    } catch (_) {}

    if (!await _hasActivePlan()) {
      try {
        await memberApi.generateHomeGymPlan({
          ...body,
          'plan_type': 'full_body',
        });
      } catch (_) {}
      if (!await _hasActivePlan()) {
        throw ApiFailure(
          'Plan was not saved. Open Plan Setup and generate again.',
          endpoint: '/plans/active',
        );
      }
    }

    await gates.setPlanDone(phone);
    try {
      await memberApi.updateHomeGymRuntime({'plan_generation_complete': true});
    } catch (_) {}
  }

  Future<bool> _hasActivePlan() async {
    try {
      final active = await memberApi.fetchActivePlan();
      final plan = active['plan'];
      return plan is Map && '${plan['id'] ?? ''}'.trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
