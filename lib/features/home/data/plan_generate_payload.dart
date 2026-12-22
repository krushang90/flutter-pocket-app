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
  final nested = profile?['member'] ?? profile?['profile'];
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
    body['custom_consent'] =
        customPlan['custom_consent'] == true || customPlan['consent'] == true;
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

/// Muscle labels shown in Custom Setup picker.
const kCustomMuscleLabels = <String>[
  'Chest',
  'Back',
  'Shoulders',
  'Legs',
  'Abs',
  'Biceps',
  'Triceps',
  'Forearms',
];

const _kBackFamily = {'back', 'lats', 'traps_neck', 'lower_back'};
const _kArmFamily = {'arms', 'biceps', 'triceps', 'forearms'};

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
      return 'legs';
    case 'glutes':
      return 'glutes';
    case 'quads':
      return 'quads';
    case 'hamstrings':
      return 'hamstrings';
    case 'calves':
      return 'calves';
    case 'abs':
      return 'abs';
    case 'obliques':
      return 'obliques';
    case 'biceps':
      return 'biceps';
    case 'triceps':
      return 'triceps';
    case 'forearms':
      return 'forearms';
    case 'arms':
      return 'arms';
    default:
      return label.trim().toLowerCase().replaceAll(' ', '_');
  }
}

String muscleCodeToLabel(String code) {
  switch (code.trim().toLowerCase()) {
    case 'chest':
      return 'Chest';
    case 'back':
      return 'Back';
    case 'shoulders':
      return 'Shoulders';
    case 'legs':
      return 'Legs';
    case 'abs':
      return 'Abs';
    case 'biceps':
      return 'Biceps';
    case 'triceps':
      return 'Triceps';
    case 'forearms':
      return 'Forearms';
    case 'arms':
      return 'Arms';
    default:
      if (code.isEmpty) return 'Abs';
      return '${code[0].toUpperCase()}${code.substring(1)}';
  }
}

bool customShouldersForbidden(Iterable<String> codes) {
  final set = {for (final c in codes) c.trim().toLowerCase()};
  if (!set.contains('shoulders')) return false;
  return set.any((c) => _kBackFamily.contains(c) || _kArmFamily.contains(c));
}

bool customPickConflictsShoulders(String code, Iterable<String> current) {
  final next = [...current.map((c) => c.trim().toLowerCase()), code.trim().toLowerCase()];
  return customShouldersForbidden(next);
}

Map<String, dynamic> normalizeCustomPlanMap(Map raw) {
  final map = Map<String, dynamic>.from(raw);
  if (map['custom_consent'] != true && map['consent'] == true) {
    map['custom_consent'] = true;
  }
  return map;
}

/// True when a local custom plan can be sent to Nest generate.
bool customPlanIsGenerateReady(Map<String, dynamic>? plan) {
  if (plan == null) return false;
  if (plan['custom_consent'] != true && plan['consent'] != true) return false;
  final days = plan['custom_days'];
  if (days is! List || days.length < 3 || days.length > 7) return false;
  for (final day in days) {
    if (day is! Map) return false;
    final codes = day['muscle_codes'];
    if (codes is! List || codes.isEmpty) return false;
  }
  return true;
}

/// Whether the plan has Nest-shaped days (designed), consent may still be false.
bool customPlanIsDesigned(Map<String, dynamic>? plan) {
  if (plan == null) return false;
  final days = plan['custom_days'];
  if (days is! List || days.length < 3 || days.length > 7) return false;
  for (final day in days) {
    if (day is! Map) return false;
    final codes = day['muscle_codes'];
    if (codes is! List || codes.isEmpty) return false;
  }
  return true;
}

int customPlanDayCount(Map<String, dynamic>? plan, {int fallback = 5}) {
  final days = plan?['custom_days'];
  if (days is List && days.isNotEmpty) return days.length;
  final named = plan?['days'];
  if (named is int && named >= 3 && named <= 7) return named;
  return fallback;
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
