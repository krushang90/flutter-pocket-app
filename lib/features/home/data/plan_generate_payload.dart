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

  var nestType = coerceNestPlanType('$planTypeRaw');
  final place = '${p['training_place'] ?? p['train_place'] ?? p['trainPlace'] ?? ''}'
      .trim()
      .toLowerCase();
  if (nestType != 'custom' &&
      (place == 'none' ||
          place == 'without_equipment' ||
          place == 'no_equipment')) {
    nestType = 'without_equipment';
  }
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
      body['custom_days'] = [
        for (final day in days)
          if (day is Map)
            {
              ...Map<String, dynamic>.from(day),
              'muscle_codes': [
                for (final code in (day['muscle_codes'] as List? ?? const []))
                  canonicalCustomMuscleCode('$code'),
              ].where((code) => code.isNotEmpty).toList(),
            }
          else
            day,
      ];
    }
    final area =
        '${customPlan['custom_area'] ?? customPlan['area'] ?? 'full_body'}'
            .trim();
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

/// Custom Setup labels from `/catalog/muscles`, filtered to the plan area.
List<String> customMuscleLabelsFromCatalog(
  List<Map<String, dynamic>> items,
  String area,
) {
  const upper = {'shoulders', 'chest', 'arms', 'abs', 'back'};
  const lower = {'legs', 'abs'};
  final key = area.trim().toLowerCase();
  final out = <String>[];
  void add(String name) {
    final label = name.trim();
    if (label.isEmpty || out.contains(label)) return;
    out.add(label);
  }

  for (final row in items) {
    final code = '${row['code'] ?? ''}'.trim().toLowerCase();
    final inArea = key.contains('upper')
        ? upper.contains(code)
        : key.contains('lower')
            ? lower.contains(code)
            : code.isNotEmpty;
    if (!inArea) continue;
    add('${row['name'] ?? ''}');
    final subs = row['sub_muscles'];
    if (subs is List) {
      for (final sub in subs.whereType<Map>()) {
        add('${sub['name'] ?? ''}');
      }
    }
  }
  return out;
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

/// Rule 24: main groups and sub-muscles the member can pick for an area.
List<String> customMuscleLabelsForArea(String area) {
  final key = area.trim().toLowerCase();
  if (key.contains('upper')) {
    return const [
      'Shoulders',
      'Chest',
      'Arms',
      'Biceps',
      'Triceps',
      'Forearms',
      'Back',
      'Lats',
      'Traps Neck',
      'Lower Back',
      'Abs',
      'Obliques',
    ];
  }
  if (key.contains('lower')) {
    return const [
      'Legs',
      'Quads',
      'Hamstrings',
      'Glutes',
      'Adductors',
      'Abductors',
      'Calves',
      'Abs',
      'Obliques',
    ];
  }
  return const [
    'Shoulders',
    'Chest',
    'Arms',
    'Biceps',
    'Triceps',
    'Forearms',
    'Back',
    'Lats',
    'Traps Neck',
    'Lower Back',
    'Legs',
    'Quads',
    'Hamstrings',
    'Glutes',
    'Adductors',
    'Abductors',
    'Calves',
    'Abs',
    'Obliques',
  ];
}

const _kBackFamily = {'back', 'lats', 'traps_neck', 'lower_back'};
const _kArmFamily = {'arms', 'biceps', 'triceps', 'forearms'};
const _kShouldersBlocked = {
  'back',
  'lats',
  'traps_neck',
  'lower_back',
  'biceps',
  'arms',
};

/// Catalog labels and stored pick codes → Nest generator muscle_codes.
String canonicalCustomMuscleCode(String raw) {
  final key = raw.trim().toLowerCase().replaceAll('&', 'and');
  switch (key) {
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
    case 'adductors':
      return 'adductors';
    case 'abductors':
      return 'abductors';
    case 'abs':
      return 'abs';
    case 'obliques':
      return 'obliques';
    case 'abs (rectus abdominis)':
    case 'abs_(rectus_abdominis)':
    case 'abs_rectus_abdominis':
    case 'rectus_abdominis':
    case 'abs_rectus':
      return 'abs_rectus';
    case 'biceps':
      return 'biceps';
    case 'triceps':
      return 'triceps';
    case 'forearms':
      return 'forearms';
    case 'arms':
      return 'arms';
    case 'lats':
      return 'lats';
    case 'traps neck':
    case 'traps and neck':
    case 'traps_and_neck':
    case 'traps_neck':
      return 'traps_neck';
    case 'lower back':
    case 'lower_back':
      return 'lower_back';
    default:
      return key.replaceAll(' ', '_');
  }
}

/// Map Custom Setup UI labels → Nest muscle_codes.
String muscleLabelToCode(String label) => canonicalCustomMuscleCode(label);

String muscleCodeToLabel(String code) {
  switch (canonicalCustomMuscleCode(code)) {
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
    case 'abs_rectus':
      return 'Abs (Rectus Abdominis)';
    case 'biceps':
      return 'Biceps';
    case 'triceps':
      return 'Triceps';
    case 'forearms':
      return 'Forearms';
    case 'arms':
      return 'Arms';
    case 'lats':
      return 'Lats';
    case 'traps_neck':
      return 'Traps & Neck';
    case 'lower_back':
      return 'Lower Back';
    case 'glutes':
      return 'Glutes';
    case 'quads':
      return 'Quads';
    case 'hamstrings':
      return 'Hamstrings';
    case 'calves':
      return 'Calves';
    case 'adductors':
      return 'Adductors';
    case 'abductors':
      return 'Abductors';
    case 'obliques':
      return 'Obliques';
    default:
      if (code.trim().isEmpty) return 'Abs';
      final label = canonicalCustomMuscleCode(code).replaceAll('_', ' ');
      return '${label[0].toUpperCase()}${label.substring(1)}';
  }
}

bool customShouldersForbidden(Iterable<String> codes) {
  final set = {for (final c in codes) canonicalCustomMuscleCode(c)};
  if (!set.contains('shoulders')) return false;
  return set.any(_kShouldersBlocked.contains);
}

bool customPickConflictsShoulders(String code, Iterable<String> current) {
  final next = [
    ...current.map(canonicalCustomMuscleCode),
    canonicalCustomMuscleCode(code),
  ];
  return customShouldersForbidden(next);
}

/// Same adjacency key Nest uses for "no muscle on two days in a row".
String customAdjacentFamilyKey(String code) {
  final c = canonicalCustomMuscleCode(code);
  if (_kBackFamily.contains(c)) return c == 'back' ? 'back' : c;
  if (_kArmFamily.contains(c)) return c == 'arms' ? 'arms' : c;
  return c;
}

bool customDayCodesClashAcrossDays(Iterable<String> dayA, Iterable<String> dayB) {
  final nextKeys = {for (final c in dayB) customAdjacentFamilyKey(c)};
  for (final code in dayA) {
    if (nextKeys.contains(customAdjacentFamilyKey(code))) return true;
  }
  return false;
}

/// Full-body 7-day designs should hit each main group once per week (Custom Setup hint).
String? customWeekMainMuscleMessage({
  required Iterable<String> allMuscleCodes,
  required String area,
  required int daysPerWeek,
}) {
  if (area != 'full_body' || daysPerWeek < 7) return null;
  final codes = {for (final c in allMuscleCodes) c.trim().toLowerCase()};
  const missing = <String, Iterable<String>>{
    'Chest': {'chest'},
    'Back': _kBackFamily,
    'Legs': {'legs', 'glutes', 'quads', 'hamstrings', 'calves'},
    'Shoulders': {'shoulders'},
    'Abs': {'abs', 'obliques', 'abs_rectus'},
    'Arms': _kArmFamily,
  };
  final gaps = <String>[];
  for (final entry in missing.entries) {
    if (!entry.value.any(codes.contains)) gaps.add(entry.key);
  }
  if (gaps.isEmpty) return null;
  return 'For a 7-day Full Body week, add at least once: ${gaps.join(', ')}.';
}

/// Client-side gate before PUT /members/me/custom-plans (mirrors Nest validateCustomDays).
String? validateCustomDaysBeforeSave({
  required List<Map<String, dynamic>> customDays,
  required String goalLabel,
  required String area,
}) {
  if (customDays.length < 3 || customDays.length > 7) {
    return 'Custom Plan needs 3–7 days.';
  }
  final goal = goalLabel.toLowerCase().contains('fat') ? 'fat_loss' : 'stay_fit';
  final limit = goal == 'fat_loss' ? 2 : 3;
  final byDay = <int, List<String>>{};
  final seenDays = <int>{};
  for (final day in customDays) {
    final dayNo = (day['day_no'] as num?)?.toInt() ?? 0;
    if (!seenDays.add(dayNo)) {
      return 'Custom Day $dayNo is listed twice.';
    }
    final raw = day['muscle_codes'];
    final codes = raw is List
        ? [
            for (final c in raw) canonicalCustomMuscleCode('${c ?? ''}'),
          ].where((c) => c.isNotEmpty).toList()
        : <String>[];
    if (codes.isEmpty) {
      return 'Custom Day $dayNo needs at least one muscle.';
    }
    if (codes.length > limit) {
      return goal == 'fat_loss'
          ? 'Fat Loss Custom days allow up to 2 muscles.'
          : 'Custom days allow up to 3 muscles.';
    }
    if (codes.toSet().length != codes.length) {
      return 'Custom Day $dayNo repeats a muscle.';
    }
    if (customShouldersForbidden(codes)) {
      return "Shoulders can't be trained on the same day as Back or Biceps.";
    }
    for (final code in codes) {
      if (!customPickInArea(code, area)) {
        return '$code is outside the ${area.replaceAll('_', ' ')} area.';
      }
    }
    byDay[dayNo] = codes;
  }
  final ordered = byDay.keys.toList()..sort();
  for (var i = 0; i < ordered.length; i++) {
    final dayNo = ordered[i];
    final codes = byDay[dayNo] ?? const [];
    final wraps = customDays.length == 7 && i == ordered.length - 1;
    if (i == ordered.length - 1 && !wraps) continue;
    final nextNo = ordered[(i + 1) % ordered.length];
    final nextCodes = byDay[nextNo] ?? const [];
    if (customDayCodesClashAcrossDays(codes, nextCodes)) {
      final clash = codes.firstWhere(
        (c) => {
          for (final n in nextCodes) customAdjacentFamilyKey(n),
        }.contains(customAdjacentFamilyKey(c)),
        orElse: () => codes.first,
      );
      return "$clash can't be on two days in a row.";
    }
  }
  final allCodes = [for (final list in byDay.values) ...list];
  return customWeekMainMuscleMessage(
    allMuscleCodes: allCodes,
    area: area,
    daysPerWeek: customDays.length,
  );
}

bool customPickInArea(String code, String area) {
  final c = canonicalCustomMuscleCode(code);
  if (area == 'full_body') return true;
  const upper = {
    'shoulders',
    'chest',
    'arms',
    'biceps',
    'triceps',
    'forearms',
    'back',
    'lats',
    'traps_neck',
    'lower_back',
    'abs',
    'obliques',
    'abs_rectus',
  };
  const lower = {
    'legs',
    'quads',
    'hamstrings',
    'glutes',
    'calves',
    'abs',
    'obliques',
    'abs_rectus',
  };
  if (area == 'upper_body') return upper.contains(c);
  return lower.contains(c);
}

Map<String, dynamic> normalizeCustomPlanMap(Map raw) {
  final map = Map<String, dynamic>.from(raw);
  if (map['custom_consent'] != true && map['consent'] == true) {
    map['custom_consent'] = true;
  }
  final days = map['custom_days'];
  if (days is List) {
    map['custom_days'] = [
      for (final day in days)
        if (day is Map)
          {
            ...Map<String, dynamic>.from(day),
            'muscle_codes': [
              for (final code in (day['muscle_codes'] as List? ?? const []))
                canonicalCustomMuscleCode('$code'),
            ].where((code) => code.isNotEmpty).toList(),
          }
        else
          day,
    ];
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
