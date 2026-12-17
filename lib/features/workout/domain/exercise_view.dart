/// Typed view over API exercise maps — keeps UI off raw key strings.
class ExerciseView {
  const ExerciseView({
    required this.raw,
    required this.id,
    required this.title,
    required this.detailsLine,
    this.kcalLabel,
    this.imageUrl,
    this.demoUrl,
    this.muscle,
  });

  final Map<String, dynamic> raw;
  final String id;
  final String title;
  final String detailsLine;
  final String? kcalLabel;
  final String? imageUrl;
  final String? demoUrl;
  final String? muscle;

  factory ExerciseView.fromMap(Map<String, dynamic> exercise) {
    final title = _title(exercise);
    final sets = exercise['sets'] ?? '-';
    final reps = exercise['reps'] ?? exercise['repetitions'] ?? '-';
    final muscle = exercise['muscle'] ??
        exercise['body_part'] ??
        exercise['category'];
    final custom = '${exercise['detail'] ?? ''}'.trim();
    final details = custom.isNotEmpty ? custom : '$sets x $reps';
    final kcal = exercise['kcal'] ?? exercise['calories'] ?? exercise['cal'];
    final image = _firstUrl(exercise, const [
      'image_url',
      'poster_url',
      'thumbnail',
      'image',
    ]);
    final demo = _firstUrl(exercise, const [
      'demo_url',
      'video_url',
      'media_url',
      'url',
    ]);
    final id = '${exercise['id'] ?? exercise['exercise_id'] ?? exercise['uuid'] ?? title}';
    return ExerciseView(
      raw: exercise,
      id: id,
      title: title,
      detailsLine: details,
      kcalLabel: kcal == null ? null : '$kcal',
      imageUrl: image,
      demoUrl: demo,
      muscle: muscle == null ? null : '$muscle',
    );
  }

  static String _title(Map<String, dynamic> exercise) {
    for (final key in ['name', 'title', 'exercise_name', 'label']) {
      final v = '${exercise[key] ?? ''}'.trim();
      if (v.isNotEmpty) return v;
    }
    return 'Exercise';
  }

  static String? _firstUrl(Map<String, dynamic> exercise, List<String> keys) {
    for (final key in keys) {
      final s = '${exercise[key] ?? ''}'.trim();
      if (s.isNotEmpty) return s;
    }
    return null;
  }
}
