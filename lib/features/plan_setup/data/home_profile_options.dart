// Goal / plan option code helpers aligned with Pocket Nest
// (`fat_loss` | `stay_fit` | `muscle_building`). Chip lists come from
// `GET /catalog/options` — no static UI trees here.

/// Canonical Nest goal codes (UI + API).
const profileGoalCodes = <String>[
  'fat_loss',
  'stay_fit',
  'muscle_building',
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
    case 'Muscle Bldg.':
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
      return 'Muscle Bldg.';
    case 'stay_fit':
    default:
      return 'Stay Fit';
  }
}

/// Label or code → Nest API goal code.
String goalApiFromLabel(String label) => normalizeProfileGoal(label);

const homeWeightUnits = <String>['kg', 'lb'];

/// Plan Setup DURATION row — fixed PDF session lengths (not signup catalog).
const kPlanSetupDurationMinutes = <int>[45, 60, 75, 90, 120];
