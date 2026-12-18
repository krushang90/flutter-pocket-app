import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';

/// Body for `POST /plans/generate` (Pocket Nest GeneratePlanDto).
Map<String, dynamic> buildPlanGeneratePayload({
  Map<String, dynamic>? profile,
  Final9Prefs? prefs,
  Map<String, dynamic>? runtime,
  List<String>? favourites,
}) {
  final nested = profile?['profile'];
  final p = nested is Map
      ? Map<String, dynamic>.from(nested)
      : (profile ?? <String, dynamic>{});
  final pocket = runtime?['runtime'] is Map
      ? Map<String, dynamic>.from(runtime!['runtime'] as Map)
      : (runtime ?? <String, dynamic>{});

  final prefsGoalLabel = prefs?.goal;
  final rawGoal = prefsGoalLabel != null && prefsGoalLabel.isNotEmpty
      ? goalApiFromLabel(prefsGoalLabel)
      : normalizeProfileGoal('${p['goal'] ?? _firstGoal(p['goals']) ?? ''}');

  final sessionFromProfile =
      p['session_minutes'] ?? p['session_duration_min'];
  final sessionMinutes = prefs?.sessionMinutes ??
      (sessionFromProfile is int
          ? sessionFromProfile
          : int.tryParse('$sessionFromProfile') ?? 45);

  final planType = prefs?.planType ??
      pocket['plan_type'] ??
      p['plan_type'] ??
      'full_body';

  final body = <String, dynamic>{
    'goal': rawGoal.isEmpty ? 'stay_fit' : rawGoal,
    'plan_type': planType == 'custom' ? 'full_body' : planType,
    'duration_min': sessionMinutes,
  };

  if (prefs != null) {
    body['cardio_extra_on'] = prefs.cardioEnabled;
    body['pro_workout_on'] = prefs.proWorkoutEnabled;
  } else {
    if (p['cardio_extra_on'] != null) {
      body['cardio_extra_on'] = p['cardio_extra_on'] == true;
    }
    if (p['pro_workout_on'] != null) {
      body['pro_workout_on'] = p['pro_workout_on'] == true;
    }
  }

  // Extra fields ignored by Nest validators but useful for legacy fallbacks.
  final experience = '${p['experience'] ?? p['experience_level'] ?? 'beginner'}'
      .trim()
      .toLowerCase();
  if (experience.isNotEmpty) body['experience'] = experience;
  if (favourites != null) {
    body['favourites'] = favourites;
  } else if (pocket['favourites'] != null) {
    body['favourites'] = pocket['favourites'];
  }

  return body;
}

/// Soft verify payload for legacy `/home-gym/plans/verify` (optional).
Map<String, dynamic> buildPlanVerifyPayload(
  Map<String, dynamic> generateResponse,
) {
  final planRaw = generateResponse['plan'];
  final planMap = planRaw is Map
      ? Map<String, dynamic>.from(planRaw)
      : null;
  final id = '${planMap?['id'] ?? generateResponse['plan_id'] ?? generateResponse['id'] ?? ''}'
      .trim();

  final body = <String, dynamic>{};
  if (id.isNotEmpty) body['plan_id'] = id;
  if (planMap != null) body['plan'] = planMap;
  if (body.isEmpty) {
    body['result'] = generateResponse;
  }
  return body;
}

String? _firstGoal(dynamic goals) {
  if (goals is List && goals.isNotEmpty) return '${goals.first}';
  return null;
}
