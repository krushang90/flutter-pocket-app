import '../validation/field_validators.dart';

/// Parse Nest `GET /members/me` (`member` + `profile`) and legacy nested maps.
Map<String, dynamic> memberProfileMap(Map<String, dynamic>? profile) {
  if (profile == null || profile.isEmpty) return <String, dynamic>{};
  final nested = profile['member'] ?? profile['profile'];
  if (nested is Map) return Map<String, dynamic>.from(nested);
  return Map<String, dynamic>.from(profile);
}

String memberDisplayName(Map<String, dynamic>? profile, {String fallback = 'Member'}) {
  final map = memberProfileMap(profile);
  final full =
      '${map['display_name'] ?? map['full_name'] ?? map['name'] ?? fallback}'.trim();
  return full.isEmpty ? fallback : full;
}

/// `male`, `female`, `other` or `prefer_not`; empty when none is saved.
String memberGender(Map<String, dynamic>? profile) {
  final raw =
      '${memberProfileMap(profile)['gender'] ?? ''}'.trim().toLowerCase();
  return switch (raw) {
    'male' || 'female' || 'other' || 'prefer_not' => raw,
    'prefer_not_to_say' || 'prefer not to say' => 'prefer_not',
    _ => '',
  };
}

/// Saved body weight, or null when it is missing or impossible.
double? memberWeightKg(Map<String, dynamic>? profile) {
  final kg = parseNumber('${memberProfileMap(profile)['weight_kg'] ?? ''}');
  return weightError(kg) == null ? kg : null;
}

String memberFirstName(Map<String, dynamic>? profile) {
  final full = memberDisplayName(profile);
  return full.split(RegExp(r'\s+')).first;
}

String memberLevelLabel(Map<String, dynamic>? profile) {
  final map = memberProfileMap(profile);
  final raw =
      '${map['experience_level'] ?? map['experience'] ?? 'intermediate'}'.toLowerCase();
  if (raw.contains('begin')) return 'Beginner';
  if (raw.contains('adv')) return 'Advanced';
  return 'Intermediate';
}
