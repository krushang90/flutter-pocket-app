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
  if (userRestSec != null) return clampSetRestSeconds(userRestSec);
  final fromRest = parseSecondsLabel('${exercise?['rest'] ?? ''}');
  if (fromRest != null && fromRest >= setRestSecondsMin) {
    return clampSetRestSeconds(fromRest);
  }
  return setRestSecondsDefault;
}
