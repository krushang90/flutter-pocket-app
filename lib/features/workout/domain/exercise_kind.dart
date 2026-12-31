import 'exercise_view.dart';

/// Nest `plan_block` wins over the older `block` / `category` keys.
String _blockText(Map<String, dynamic> exercise) {
  for (final key in const ['plan_block', 'block', 'category']) {
    final value = '${exercise[key] ?? ''}'.trim().toLowerCase();
    if (value.isNotEmpty) return value;
  }
  return '';
}

/// equipment, core, floor, cardio or pro. Null when the block is not known.
String? _knownBlock(Map<String, dynamic> exercise) {
  final text = _blockText(exercise);
  if (text.contains('cardio')) return 'cardio';
  if (text.contains('floor')) return 'floor';
  if (text.contains('mobility') || text.contains('pro')) return 'pro';
  if (text == 'equipment' || text == 'core') return text;
  return null;
}

String _titleText(Map<String, dynamic> exercise) =>
    ExerciseView.fromMap(exercise).title.toLowerCase();

bool workoutIsCardio(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final block = _knownBlock(exercise);
  if (block != null) return block == 'cardio';
  final title = _titleText(exercise);
  return title.contains('treadmill') ||
      title.contains('elliptical') ||
      title.contains('rowing') ||
      title.contains('stair') ||
      title.contains('skierg') ||
      title.contains('bicycle');
}

bool workoutIsPro(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final block = _knownBlock(exercise);
  if (block != null) return block == 'pro';
  return _titleText(exercise).contains('stretch');
}

/// Skater, Mountain Climber and Jumping Jack stay Floor Work in any strength block.
bool workoutIsFloor(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  final block = _knownBlock(exercise);
  if (block == 'floor') return true;
  if (block == 'cardio' || block == 'pro') return false;
  final title = _titleText(exercise);
  return title.contains('skater') ||
      title.contains('mountain climber') ||
      title.contains('jumping jack');
}

/// Nest `is_hold` first, then the hold seconds. The name is used only when
/// Nest sent neither.
bool workoutIsHold(Map<String, dynamic>? exercise) {
  if (exercise == null) return false;
  if (exercise['hold'] == true) return true;
  final catalog = exercise['catalog'];
  for (final raw in [
    exercise['is_hold'],
    if (catalog is Map) catalog['is_hold'],
  ]) {
    if (raw is bool) return raw;
  }
  final hasHoldField = exercise.containsKey('plan_hold_seconds') ||
      exercise.containsKey('hold_seconds');
  if (hasHoldField) {
    final seconds = num.tryParse(
      '${exercise['plan_hold_seconds'] ?? exercise['hold_seconds']}',
    );
    return seconds != null && seconds > 0;
  }
  final title = _titleText(exercise);
  final reps =
      '${exercise['reps'] ?? exercise['duration'] ?? ''}'.toLowerCase();
  return title.contains('hold') ||
      title.contains('plank') ||
      reps.contains('sec') ||
      reps.contains(' s');
}

/// Equipment and Core count toward the 50% swap limit and the 3-skip offer.
bool workoutIsStrength(Map<String, dynamic>? exercise) =>
    exercise != null &&
    !workoutIsCardio(exercise) &&
    !workoutIsPro(exercise) &&
    !workoutIsFloor(exercise);

bool workoutCanSwap(Map<String, dynamic>? exercise) =>
    workoutIsStrength(exercise) || workoutIsCardio(exercise);

/// The catalog id behind a session row. Never the session-exercise id.
String? workoutCatalogId(Map<String, dynamic>? exercise) {
  if (exercise == null) return null;
  final catalog = exercise['catalog'];
  for (final raw in [
    exercise['exercise_id'],
    if (catalog is Map) catalog['id'],
  ]) {
    final id = '${raw ?? ''}'.trim();
    if (id.isNotEmpty) return id;
  }
  return null;
}

/// Planned seconds for each hold set. An added set repeats the last length.
List<int> workoutHoldSeconds(
  Map<String, dynamic>? exercise, {
  required int setCount,
  required String experience,
}) {
  int? seconds(Object? value) {
    if (value is num) return value.round();
    return int.tryParse('$value');
  }

  final raw = exercise?['hold_set_seconds'];
  if (raw is List && raw.isNotEmpty) {
    return [
      for (var i = 0; i < setCount; i++)
        seconds(raw[i < raw.length ? i : raw.length - 1]) ?? 45,
    ];
  }
  final level = experience.toLowerCase();
  var planned = seconds(
    exercise?['hold_seconds'] ?? exercise?['plan_hold_seconds'],
  );
  if (planned == null || planned <= 0) {
    // sec_per_rep is a hold length only on a hold form; a reps form has 3-5 s.
    final perRep = seconds(
      exercise?['sec_per_rep'] ?? exercise?['plan_sec_per_rep'],
    );
    planned = perRep != null && perRep >= 15 ? perRep : null;
  }
  if (planned == null && level.contains('adv')) planned = 60;
  if (level.contains('inter') && setCount >= 3) {
    return [
      for (var i = 0; i < setCount; i++) i == setCount - 1 ? 60 : 45,
    ];
  }
  return List<int>.filled(setCount, planned ?? 45);
}
