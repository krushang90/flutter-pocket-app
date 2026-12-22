import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../equipment/data/equipment_image_resolve.dart';
import '../domain/exercise_view.dart';

/// Fixed square thumb for Workout list / session header.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({
    super.key,
    required this.view,
    this.size = 52,
  });

  final ExerciseView view;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.hardEdge,
        child: ColoredBox(
          color: AppColors.canvasGrey,
          child: _image() ?? _blockIcon(),
        ),
      ),
    );
  }

  Widget? _image() {
    final asset = view.assetPath?.trim();
    if (asset != null && asset.isNotEmpty) {
      return Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => _blockIcon(),
      );
    }
    final network = _network();
    if (network != null) return network;
    final fallback = equipmentAssetForExerciseName(view.title);
    if (fallback != null && fallback.isNotEmpty) {
      return Image.asset(
        fallback,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => _blockIcon(),
      );
    }
    return null;
  }

  Widget? _network() {
    final url = view.imageUrl?.trim();
    if (url == null || url.isEmpty || isPlaceholderExerciseImageUrl(url)) {
      return null;
    }
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => _blockIcon(),
    );
  }

  Widget _blockIcon() {
    final block = (view.block ?? '').toLowerCase();
    IconData icon = Icons.fitness_center;
    if (block.contains('cardio')) {
      icon = Icons.directions_run;
    } else if (block.contains('pro') ||
        block.contains('stretch') ||
        block.contains('mobility')) {
      icon = Icons.self_improvement;
    } else if (block.contains('core') || block.contains('floor')) {
      icon = Icons.sports_gymnastics;
    }
    return Center(
      child: Icon(icon, color: AppColors.muted, size: size * 0.42),
    );
  }
}
