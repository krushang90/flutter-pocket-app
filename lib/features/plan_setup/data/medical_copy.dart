const kDoctorConsentCopy =
    'You selected a medical condition. Please check with your doctor before exercising.';

const kDoctorConsentTick = 'My doctor has cleared me to exercise.';

const kMedicalOtherStop =
    "A medical problem asks for your doctor's OK. 'Other' stops here: please consult your doctor.";

String medicalReminderLine(List<String> problems) {
  final names = [
    for (final raw in problems)
      if (raw.trim().isNotEmpty && raw.trim().toLowerCase() != 'none') raw.trim(),
  ];
  final joined = names.isEmpty ? 'a medical condition' : names.join(', ');
  return 'You have $joined on your profile. Exercise only as your doctor advised. Stop if you feel unwell.';
}

bool medicalListHasOther(List<String> problems) =>
    problems.any((p) => p.trim().toLowerCase() == 'other');

Set<String> removedMusclesForMedical(
  List<String> problems,
  List<Map<String, dynamic>> catalog,
) {
  final wanted = {
    for (final p in problems) p.trim().toLowerCase(),
  };
  final out = <String>{};
  for (final row in catalog) {
    final name = '${row['name'] ?? row['label'] ?? ''}'.trim().toLowerCase();
    final code = '${row['code'] ?? ''}'.trim().toLowerCase();
    if (!wanted.contains(name) && !wanted.contains(code)) continue;
    final excluded = row['excluded_sub_muscles'] ??
        row['removed_muscles'] ??
        row['muscles'];
    if (excluded is List) {
      for (final item in excluded) {
        if (item is Map) {
          final c = '${item['code'] ?? item['name'] ?? ''}'.trim().toLowerCase();
          if (c.isNotEmpty) out.add(c);
        } else {
          final c = '$item'.trim().toLowerCase();
          if (c.isNotEmpty) out.add(c);
        }
      }
    }
    // Heart condition removes no muscles. Hernia/Pregnancy remove Abs.
    if (name.contains('hernia') || name.contains('pregnan')) out.add('abs');
    if (name.contains('osteoporosis') || name.contains('slipped')) {
      out.add('abs');
      out.add('lower_back');
    }
  }
  return out;
}

String nestNameFromRow(Map row, String nestedKey) {
  final nested = row[nestedKey];
  if (nested is Map) {
    final name = '${nested['name'] ?? nested['label'] ?? ''}'.trim();
    if (name.isNotEmpty) return name;
  }
  return '${row['name'] ?? row['label'] ?? ''}'.trim();
}
