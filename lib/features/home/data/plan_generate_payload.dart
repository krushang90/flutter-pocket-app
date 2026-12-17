import '../../plan_setup/data/final9_prefs_store.dart';
import '../../plan_setup/data/home_profile_options.dart';

/// Body for `POST /home-gym/plans/generate` — matches mobile-shared
/// `generateHomeGymPlan` (Final9 planner input on the backend).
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

  final experience = '${p['experience'] ?? 'beginner'}'.trim().isEmpty
      ? 'beginner'
      : '${p['experience'] ?? 'beginner'}'.trim().toLowerCase();

  final gender = '${p['gender'] ?? 'male'}'.trim().isEmpty
      ? 'male'
      : '${p['gender'] ?? 'male'}'.trim().toLowerCase();

  final sessionFromProfile = p['session_minutes'];
  final sessionMinutes = prefs?.sessionMinutes ??
      (sessionFromProfile is int
          ? sessionFromProfile
          : int.tryParse('$sessionFromProfile') ?? 45);

  final injuries = <String>{};
  if (prefs != null) {
    injuries.addAll(prefs.injuries.where((i) => i != 'None'));
  }
  final rawInjuries = p['injuries'];
  if (rawInjuries is List) {
    for (final item in rawInjuries) {
      final s = '$item'.trim();
      if (s.isNotEmpty && s != 'None') injuries.add(s);
    }
  }

  final body = <String, dynamic>{
    'goal': rawGoal.isEmpty ? 'general' : rawGoal,
    'experience': experience,
    'gender': gender,
    'session_minutes': sessionMinutes,
    'injuries': injuries.toList(),
  };

  if (prefs != null) {
    body['plan_type'] = prefs.planType;
    body['medical_problems'] = prefs.medicalProblems;
    body['medical_consent'] = prefs.medicalConsent;
    body['include_cardio'] = prefs.cardioEnabled;
    body['include_outdoor'] = prefs.outdoorCardioEnabled;
    body['include_pro'] = prefs.proWorkoutEnabled;
    body['dont_show_again'] = prefs.dontShowAgainIds;
    body['session_minutes'] = prefs.sessionMinutes;
  }

  final planType = body['plan_type'] ?? pocket['plan_type'] ?? p['plan_type'];
  if (planType != null) body['plan_type'] = planType;
  final trainPlace = pocket['train_place'] ?? p['train_place'];
  if (trainPlace != null) body['train_place'] = trainPlace;
  if (pocket['cardio_names'] != null) body['cardio_names'] = pocket['cardio_names'];
  if (pocket['days_per_week'] != null) body['days_per_week'] = pocket['days_per_week'];
  if (pocket['workout_days_done'] != null) {
    body['workout_days_done'] = pocket['workout_days_done'];
  }
  if (pocket['custom_days'] != null) body['custom_days'] = pocket['custom_days'];
  if (favourites != null) {
    body['favourites'] = favourites;
  } else if (pocket['favourites'] != null) {
    body['favourites'] = pocket['favourites'];
  }
  body['gender'] = '${p['gender'] ?? body['gender'] ?? 'male'}';

  return body;
}

/// Body for `POST /home-gym/plans/verify` — never empty `{}`.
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
