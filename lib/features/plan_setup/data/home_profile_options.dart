// Thin goal / plan option codes aligned with Pocket Nest
// (`fat_loss` | `stay_fit` | `muscle_building`). Labels may be overridden
// later from catalog content; large static equipment lists live elsewhere.

/// Canonical Nest goal codes (UI + API).
const profileGoalCodes = <String>[
  'fat_loss',
  'stay_fit',
  'muscle_building',
];

/// Minimal labeled goals for signup / plan setup chips.
const homeGoals = <({String value, String label})>[
  (value: 'fat_loss', label: 'Fat Loss'),
  (value: 'stay_fit', label: 'Stay Fit'),
  (value: 'muscle_building', label: 'Muscle Building'),
];

/// Normalize any API / demo / legacy goal string into a Nest goal code.
String normalizeProfileGoal(String? code) {
  switch (code) {
    case 'fat_loss':
    case 'Belly fat lose':
    case 'Fat Loss':
      return 'fat_loss';
    case 'muscle_building':
    case 'muscle_gain':
    case 'muscle':
    case 'Muscle building':
    case 'Muscle Building':
      return 'muscle_building';
    case 'stay_fit':
    case 'recomp':
    case 'general':
    case 'strength':
    case 'Keep fit and active':
    case 'Stay Fit':
      return 'stay_fit';
    default:
      if (code != null && profileGoalCodes.contains(code)) return code;
      return 'stay_fit';
  }
}

/// API goal codes → short UI labels.
String goalLabelFromApi(String? code) {
  switch (normalizeProfileGoal(code)) {
    case 'fat_loss':
      return 'Fat Loss';
    case 'muscle_building':
      return 'Muscle Building';
    case 'stay_fit':
    default:
      return 'Stay Fit';
  }
}

/// Label or code → Nest API goal code.
String goalApiFromLabel(String label) => normalizeProfileGoal(label);

/// Minimal plan type codes (Nest GeneratePlanDto).
const homePlanTypes = <({String value, String label})>[
  (value: 'full_body', label: 'Full Body'),
  (value: 'upper_body', label: 'Upper Body'),
  (value: 'lower_body', label: 'Lower Body'),
  (value: 'without_equipment', label: 'Without Equipment'),
];

const homeWeightUnits = <String>['kg', 'lb'];

const sessionMinutePresets = <int>[45, 60, 75, 90, 120];
