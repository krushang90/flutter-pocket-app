import '../../equipment/data/equipment_image_resolve.dart';
import '../../equipment/data/home_equipment_catalog.dart';

/// Typed view over API exercise maps — keeps UI off raw key strings.
class ExerciseView {
  const ExerciseView({
    required this.raw,
    required this.id,
    required this.title,
    required this.detailsLine,
    this.kcalLabel,
    this.imageUrl,
    this.assetPath,
    this.demoUrl,
    this.muscle,
    this.block,
  });

  final Map<String, dynamic> raw;
  final String id;
  final String title;
  final String detailsLine;
  final String? kcalLabel;
  final String? imageUrl;
  final String? assetPath;
  final String? demoUrl;
  final String? muscle;
  final String? block;

  factory ExerciseView.fromMap(Map<String, dynamic> exercise) {
    final title = _title(exercise);
    final block = '${exercise['block'] ?? exercise['category'] ?? exercise['plan_block'] ?? ''}'
        .trim()
        .toLowerCase();
    final sets = exercise['sets'] ?? exercise['plan_sets'] ?? '-';
    final repsMin = exercise['reps_min'] ?? exercise['plan_reps_min'];
    final repsMax =
        exercise['reps_max'] ?? exercise['plan_reps_max'] ?? exercise['repetitions'];
    final reps = exercise['reps'] ??
        (repsMin != null && repsMax != null && '$repsMin' != '$repsMax'
            ? '$repsMin-$repsMax'
            : '${repsMin ?? repsMax ?? '-'}');
    final muscle = exercise['muscle'] ??
        exercise['body_part'] ??
        exercise['category'];
    final custom = '${exercise['detail'] ?? ''}'.trim();
    final details = custom.isNotEmpty
        ? custom
        : _detailsLine(
            exercise: exercise,
            block: block,
            sets: sets,
            reps: reps,
          );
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
    final id =
        '${exercise['id'] ?? exercise['exercise_id'] ?? exercise['uuid'] ?? title}';
    final asset = _localAssetFor(title, image);
    return ExerciseView(
      raw: exercise,
      id: id,
      title: title,
      detailsLine: details,
      kcalLabel: kcal == null ? null : '$kcal',
      imageUrl: image,
      assetPath: asset,
      demoUrl: demo,
      muscle: muscle == null ? null : '$muscle',
      block: block.isEmpty ? null : block,
    );
  }

  static String _detailsLine({
    required Map<String, dynamic> exercise,
    required String block,
    required Object sets,
    required Object reps,
  }) {
    final isCardio = block.contains('cardio');
    final planned = _asInt(exercise['planned_seconds']);
    final secPerRep = _asInt(exercise['sec_per_rep'] ?? exercise['plan_sec_per_rep']);
    final durationSec = planned ??
        (isCardio && secPerRep != null && secPerRep >= 60 ? secPerRep : null);
    if (durationSec != null && durationSec >= 60) {
      final mins = (durationSec / 60).round();
      return mins <= 1 ? '1 min' : '$mins min';
    }
    if (isCardio && '$sets' == '1' && ('$reps' == '1' || '$reps' == '-')) {
      return '15 min';
    }
    return '$sets x $reps';
  }

  static int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse('$v');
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
    final catalog = exercise['catalog'];
    if (catalog is Map) {
      for (final key in keys) {
        final s = '${catalog[key] ?? ''}'.trim();
        if (s.isNotEmpty) return s;
      }
    }
    return null;
  }

  /// Bundled webp is offline fallback only; Nest `image_url` wins in the thumb.
  static String? _localAssetFor(String title, String? networkUrl) {
    if (networkUrl != null && networkUrl.isNotEmpty) return null;
    final legacy = findCatalogItemByName(title);
    if (legacy != null) {
      return equipmentAssetPathFor(legacy);
    }
    return cardioAssetForId('cardio__${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}', name: title);
  }
}
