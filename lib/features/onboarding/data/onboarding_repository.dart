import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/network/member_api.dart';
import '../../../core/storage/onboarding_store.dart';
import '../../auth/domain/auth_models.dart';
import '../../equipment/data/home_equipment_catalog.dart';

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

    if (await _hasActivePlan()) {
      try {
        await memberApi.updateHomeGymRuntime({'plan_generation_complete': true});
      } catch (_) {}
      return AuthStatus.authenticated;
    }

    return AuthStatus.needsPlanGeneration;
  }

  Future<void> selectPocketProduct(String phone) =>
      gates.setProductSelected(phone);

  Future<void> submitHomeOnboarding(HomeOnboardingPayload payload) async {
    try {
      await memberApi.updateHomeGymProfile(payload.toApiJson());
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/home-gym/profile');
    }
    await persistSignupHealth(payload);
  }

  Future<void> persistSignupHealth(HomeOnboardingPayload payload) async {
    final injuryLabels = payload.injuries
        .where((i) => i.trim().isNotEmpty && i != 'None')
        .toList();
    try {
      await memberApi.replaceMembersInjuries(
        injuryIds: injuryLabels,
        labels: injuryLabels,
      );
      await memberApi.replaceMembersMedical(
        medicalIds: payload.medicalProblems
            .where((m) => m.trim().isNotEmpty)
            .toList(),
        labels: payload.medicalProblems
            .where((m) => m.trim().isNotEmpty)
            .toList(),
        consent: payload.medicalConsent,
      );
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/members/me/injuries');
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

  Future<void> completePlanGeneration(String phone) async {
    Map<String, dynamic> profile;
    try {
      profile = await memberApi.fetchHomeGymProfile();
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/members/me');
    }
    final nestedRaw = profile['member'] ?? profile['profile'] ?? profile;
    if (nestedRaw is! Map) {
      throw ApiFailure(
        'Could not load your profile. Try again.',
        endpoint: '/members/me',
      );
    }
    final nested = Map<String, dynamic>.from(nestedRaw);
    final place =
        '${nested['training_place'] ?? nested['train_place'] ?? nested['trainPlace'] ?? ''}'
            .trim();
    if (place != 'gym' && place != 'home' && place != 'none') {
      throw ApiFailure(
        'Could not read where you train. Try again.',
        endpoint: '/members/me',
      );
    }
    var hasStrength = place != 'none';
    if (place != 'none') {
      try {
        final live = await memberApi.fetchHomeGymEquipment(place: place);
        final rows = live['equipment'];
        final ids = <String>[
          if (rows is List)
            for (final row in rows.whereType<Map>())
              if (row['selected'] == true)
                '${row['equipment_item_id'] ?? row['id'] ?? ''}',
        ].where((id) => id.trim().isNotEmpty).toList();
        hasStrength = equipmentListHasStrength(ids);
      } catch (e) {
        throw mapDioToApiFailure(e, endpoint: '/members/me/equipment');
      }
    }
    final goal = '${nested['goal'] ?? ''}'.trim().toLowerCase();
    var planType = (await gates.firstPlanType(phone)) ?? 'full_body';
    if (goal.contains('fat') &&
        (planType == 'upper_body' || planType == 'lower_body')) {
      planType = 'full_body';
    }
    if (place == 'none' || !hasStrength) {
      planType = 'without_equipment';
    }
    final body = <String, dynamic>{'plan_type': planType};
    try {
      await memberApi.generateHomeGymPlan(body);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: '/plans/generate');
    }
    if (!await _hasActivePlan()) {
      throw ApiFailure(
        'Plan was not saved. Open Plan Setup and generate again.',
        endpoint: '/plans/active',
      );
    }

    await gates.setPlanDone(phone);
    await gates.clearFirstPlanType(phone);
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
