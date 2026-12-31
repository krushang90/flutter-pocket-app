const setRestSecondsMin = 30;
const setRestSecondsMax = 60;
const setRestSecondsDefault = 60;
const exerciseRestSecondsMin = 30;
const exerciseRestSecondsMax = 120;
const exerciseRestSecondsDefault = 120;
const restSecondsStep = 15;

int clampSetRestSeconds(num sec) {
  final v = sec.round();
  return v.clamp(setRestSecondsMin, setRestSecondsMax);
}

int clampExerciseRestSeconds(num sec) {
  final v = sec.round();
  return v.clamp(exerciseRestSecondsMin, exerciseRestSecondsMax);
}

/// 90 was the old default, so a saved 90 means the member never chose a value.
int savedExerciseRestSeconds(int saved) =>
    saved == 90 ? exerciseRestSecondsDefault : clampExerciseRestSeconds(saved);

int? parseSecondsLabel(String? label) {
  final s = (label ?? '').trim().toLowerCase();
  if (s.isEmpty) return null;
  final min = RegExp(r'(\d+(?:\.\d+)?)\s*min').firstMatch(s);
  if (min != null) return (double.parse(min.group(1)!) * 60).round();
  final sec = RegExp(r'(\d+(?:\.\d+)?)\s*(?:sec|s)\b').firstMatch(s);
  if (sec != null) return double.parse(sec.group(1)!).round();
  return null;
}

int restSecondsForExercise(
  Map<String, dynamic>? exercise, {
  int? userRestSec,
}) {
  final fromPayload = exercise?['rest_set_sec'];
  if (fromPayload is num && fromPayload > 0) {
    return clampSetRestSeconds(fromPayload);
  }
  final parsedPayload = int.tryParse('${fromPayload ?? ''}');
  if (parsedPayload != null && parsedPayload > 0) {
    return clampSetRestSeconds(parsedPayload);
  }
  if (userRestSec != null) return clampSetRestSeconds(userRestSec);
  final fromRest = parseSecondsLabel('${exercise?['rest'] ?? ''}');
  if (fromRest != null && fromRest >= setRestSecondsMin) {
    return clampSetRestSeconds(fromRest);
  }
  return setRestSecondsDefault;
}

/// Seconds of rest after this exercise. `0` means skip the rest screen.
int restAfterSecondsForExercise(
  Map<String, dynamic>? exercise, {
  int? userRestSec,
}) {
  final raw = exercise?['rest_after_sec'];
  if (raw != null && '$raw'.trim().isNotEmpty && '$raw' != 'null') {
    final parsed = raw is num ? raw.round() : int.tryParse('$raw');
    if (parsed == null) return userRestSec ?? exerciseRestSecondsDefault;
    if (parsed <= 0) return 0;
    return clampExerciseRestSeconds(parsed);
  }
  final block =
      '${exercise?['block'] ?? exercise?['plan_block'] ?? exercise?['category'] ?? ''}'
          .toLowerCase();
  if (block.contains('cardio') ||
      block.contains('pro') ||
      block.contains('mobility')) {
    return 0;
  }
  return clampExerciseRestSeconds(userRestSec ?? exerciseRestSecondsDefault);
}
