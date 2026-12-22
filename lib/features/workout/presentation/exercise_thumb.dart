import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_network_image.dart';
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
    final url = view.imageUrl?.trim();
    if (url == null || url.isEmpty || isPlaceholderExerciseImageUrl(url)) {
      return null;
    }
    return PocketNetworkImage(
      url: url,
      size: size,
      placeholder: _blockIcon(),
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