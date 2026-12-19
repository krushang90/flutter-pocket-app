/// Rule 21 favourite caps and the member-facing replace line.
class FavouriteSlot {
  const FavouriteSlot({
    required this.name,
    required this.muscle,
    required this.type,
    this.exerciseId,
    this.imageUrl,
  });

  final String name;
  final String muscle;
  final String type;
  final String? exerciseId;
  final String? imageUrl;

  Map<String, String> toJson() => {
        'muscle': muscle,
        'type': type,
        if (exerciseId != null && exerciseId!.isNotEmpty) 'exercise_id': exerciseId!,
        if (imageUrl != null && imageUrl!.isNotEmpty) 'image_url': imageUrl!,
      };

  factory FavouriteSlot.fromJson(String name, Map<String, dynamic> json) {
    return FavouriteSlot(
      name: name,
      muscle: '${json['muscle'] ?? ''}',
      type: '${json['type'] ?? ''}',
      exerciseId: '${json['exercise_id'] ?? ''}'.trim().isEmpty
          ? null
          : '${json['exercise_id']}'.trim(),
      imageUrl: '${json['image_url'] ?? ''}'.trim().isEmpty
          ? null
          : '${json['image_url']}'.trim(),
    );
  }
}

String favouriteTitle(Map<String, dynamic> exercise) {
  for (final key in ['name', 'title', 'exercise_name', 'label']) {
    final value = '${exercise[key] ?? ''}'.trim();
    if (value.isNotEmpty) return value;
  }
  return 'Exercise';
}

String favouriteMuscle(Map<String, dynamic> exercise) {
  final primary = exercise['primary'];
  if (primary is List && primary.isNotEmpty) {
    final first = '${primary.first}'.trim();
    if (first.isNotEmpty) return _titleCase(first);
  }
  final muscle = '${exercise['muscle'] ?? exercise['body_part'] ?? ''}'.trim();
  if (muscle.isNotEmpty) return _titleCase(muscle);
  return 'Chest';
}

String favouriteType(Map<String, dynamic> exercise) {
  final cat = '${exercise['category'] ?? exercise['block'] ?? ''}'.toLowerCase();
  final title = favouriteTitle(exercise).toLowerCase();
  if (cat.contains('cardio') ||
      title.contains('treadmill') ||
      title.contains('elliptical') ||
      title.contains('rowing') ||
      title.contains('stair') ||
      title.contains('skierg') ||
      title.contains('bicycle') ||
      title.contains('walk') ||
      title.contains('interval run')) {
    return 'Cardio';
  }
  if (cat.contains('mobility') ||
      cat.contains('pro') ||
      title.contains('stretch')) {
    return 'Pro Workout';
  }
  final muscle = '${exercise['muscle'] ?? ''}'.toLowerCase();
  final block = '${exercise['block'] ?? ''}'.toLowerCase();
  if (block.contains('core') ||
      block.contains('floor') ||
      cat.contains('core') ||
      muscle.contains('abs') ||
      title.contains('plank') ||
      title.contains('hold') ||
      title.contains('crunch') ||
      title.contains('back extension')) {
    return 'Core';
  }
  return 'Equipment';
}

bool favouriteAllowed(Map<String, dynamic> exercise) =>
    favouriteType(exercise) != 'Cardio';

String favouriteCapMessage(String muscle, String type) =>
    'You already have 3 favourites for $muscle ($type). Replace one?';

List<FavouriteSlot> favouritesInGroup(
  List<String> names,
  Map<String, FavouriteSlot> details,
  String muscle,
  String type,
) {
  return [
    for (final name in names)
      if ((details[name]?.muscle ?? '') == muscle &&
          (details[name]?.type ?? '') == type)
        details[name]!,
  ];
}

String _titleCase(String raw) {
  final cleaned = raw.replaceAll('_', ' ').trim();
  if (cleaned.isEmpty) return cleaned;
  return cleaned
      .split(RegExp(r'\s+'))
      .map((part) => part.isEmpty
          ? part
          : '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}')
      .join(' ');
}
