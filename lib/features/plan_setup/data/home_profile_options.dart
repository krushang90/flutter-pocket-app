// Locked create/edit options from APK homeProfileOptions.ts (member-apk-v0.6.42).

const homeGoals = <({String value, String label})>[
  (value: 'Belly fat lose', label: 'Belly fat lose'),
  (value: 'Muscle building', label: 'Muscle building'),
  (value: 'Keep fit and active', label: 'Keep fit and active'),
];

/// Canonical codes for Profile dropdown (must match DropdownMenuItem values).
const profileGoalCodes = <String>[
  'fat_loss',
  'muscle_gain',
  'recomp',
  'general',
];

/// Normalize any API / demo goal string into a Profile dropdown value.
String normalizeProfileGoal(String? code) {
  switch (code) {
    case 'fat_loss':
    case 'Belly fat lose':
    case 'Fat Loss':
      return 'fat_loss';
    case 'muscle_gain':
    case 'muscle':
    case 'Muscle building':
    case 'Muscle Building':
      return 'muscle_gain';
    case 'recomp':
      return 'recomp';
    case 'general':
    case 'strength':
    case 'Keep fit and active':
    case 'Stay Fit':
      return 'general';
    default:
      if (code != null && profileGoalCodes.contains(code)) return code;
      return 'general';
  }
}

/// API goal codes used elsewhere → human APK labels.
String goalLabelFromApi(String? code) {
  switch (normalizeProfileGoal(code)) {
    case 'fat_loss':
      return 'Fat Loss';
    case 'muscle_gain':
      return 'Muscle Building';
    case 'recomp':
    case 'general':
    default:
      return 'Stay Fit';
  }
}

String goalApiFromLabel(String label) {
  switch (label) {
    case 'Belly fat lose':
    case 'Fat Loss':
      return 'fat_loss';
    case 'Muscle building':
    case 'Muscle Building':
      return 'muscle_gain';
    default:
      return 'general';
  }
}

const homeInjuries = <String>[
  'None',
  'Shoulder',
  'Knee',
  'Lower back',
  'Wrist',
  'Neck pain / stiff neck',
  'Shoulder pain (rotator cuff, frozen shoulder)',
  'Chest strain',
  "Elbow pain (tennis / golfer's elbow)",
  'Wrist pain',
  'Upper back pain',
  'Lower back pain',
  'Abdominal strain',
  'Groin strain',
  'Hamstring strain',
  'Knee pain',
  'Calf strain / Achilles pain',
];

const homeMedicalProblems = <String>[
  'Heart condition',
  'High blood pressure',
  'Asthma',
  'COPD or other lung disease',
  'Diabetes',
  'Thyroid problem',
  'Kidney disease',
  'Liver disease',
  'Arthritis',
  'Osteoporosis',
  'Slipped disc',
  'Recent surgery',
  'Epilepsy / seizures',
  'Stroke',
  'Cancer (under treatment)',
  'Hernia',
  'Pregnancy',
  'Other',
];

const homePlanTypes = <({String value, String label})>[
  (value: 'full_body', label: 'Full Body'),
  (value: 'upper_body', label: 'Upper Body'),
  (value: 'lower_body', label: 'Lower Body'),
  (value: 'custom', label: 'Custom Plan'),
];

const homeWeightUnits = <String>['kg', 'lb'];

const sessionMinutePresets = <int>[45, 60, 75, 90, 120];
