import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';

/// Body for `POST /plans/generate` (Pocket Nest GeneratePlanDto).
Map<String, dynamic> buildPlanGeneratePayload({
  Map<String, dynamic>? profile,
  Final9Prefs? prefs,
  Map<String, dynamic>? runtime,
  List<String>? favourites,
  Map<String, dynamic>? customPlan,
}) {
  final nested = profile?['profile'] ?? profile?['member'];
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

  final planTypeRaw = prefs?.planType ??
      pocket['plan_type'] ??
      p['plan_type'] ??
      'full_body';

  final nestType = coerceNestPlanType('$planTypeRaw');
  final body = <String, dynamic>{
    'goal': rawGoal.isEmpty ? 'stay_fit' : rawGoal,
    'plan_type': nestType,
    'duration_min': sessionMinutes,
  };

  if (prefs != null) {
    body['cardio_extra_on'] = prefs.cardioEnabled;
    body['pro_workout_on'] = prefs.proWorkoutEnabled;
    body['outdoor_cardio_on'] = prefs.outdoorCardioEnabled;
  } else {
    if (p['cardio_extra_on'] != null) {
      body['cardio_extra_on'] = p['cardio_extra_on'] == true;
    }
    if (p['pro_workout_on'] != null) {
      body['pro_workout_on'] = p['pro_workout_on'] == true;
    }
    if (p['outdoor_cardio_on'] != null) {
      body['outdoor_cardio_on'] = p['outdoor_cardio_on'] == true;
    }
  }

  // Rule 24: custom plans must send Nest custom_* fields (never coerce away).
  if (nestType == 'custom' && customPlan != null) {
    final days = customPlan['custom_days'];
    if (days is List && days.isNotEmpty) {
      body['custom_days'] = days;
    }
    final area = '${customPlan['custom_area'] ?? 'full_body'}'.trim();
    if (area.isNotEmpty) body['custom_area'] = area;
    body['custom_consent'] = customPlan['custom_consent'] == true;
  }

  // Nest GeneratePlanDto is forbidNonWhitelisted — only allowed keys above.
  return body;
}

/// Nest templates including Rule 24 `custom`.
String coerceNestPlanType(String raw) {
  switch (raw.trim()) {
    case 'without_equipment':
      return 'without_equipment';
    case 'upper_body':
      return 'upper_body';
    case 'lower_body':
      return 'lower_body';
    case 'custom':
      return 'custom';
    case 'full_body':
    default:
      return 'full_body';
  }
}

/// Map Custom Setup UI labels → Nest muscle_codes.
String muscleLabelToCode(String label) {
  switch (label.trim().toLowerCase()) {
    case 'chest':
      return 'chest';
    case 'back':
      return 'back';
    case 'shoulders':
      return 'shoulders';
    case 'legs':
    case 'glutes':
    case 'quads':
    case 'hamstrings':
    case 'calves':
      return 'legs';
    case 'abs':
    case 'obliques':
      return 'abs';
    case 'biceps':
    case 'triceps':
    case 'arms':
    case 'forearms':
      return 'arms';
    default:
      return label.trim().toLowerCase().replaceAll(' ', '_');
  }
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
