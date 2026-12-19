import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/exercise_view.dart';
import 'exercise_thumb.dart';

/// Muted looping demo from Nest `video_url`, with figure/thumb fallback.
class ExerciseDemoPlayer extends StatefulWidget {
  const ExerciseDemoPlayer({
    super.key,
    required this.view,
    this.height = 160,
  });

  final ExerciseView view;
  final double height;

  @override
  State<ExerciseDemoPlayer> createState() => _ExerciseDemoPlayerState();
}

class _ExerciseDemoPlayerState extends State<ExerciseDemoPlayer> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(covariant ExerciseDemoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.view.demoUrl != widget.view.demoUrl) {
      _controller?.dispose();
      _controller = null;
      _open();
    }
  }

  Future<void> _open() async {
    final url = widget.view.demoUrl?.trim();
    if (url == null || url.isEmpty) return;
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      await controller.dispose();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller?.value.isInitialized == true;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: ColoredBox(
          color: AppColors.navy,
          child: ready
              ? FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _controller!.value.size.width,
                    height: _controller!.value.size.height,
                    child: VideoPlayer(_controller!),
                  ),
                )
              : Center(child: ExerciseThumb(view: widget.view, size: 72)),
        ),
      ),
    );
  }
}
