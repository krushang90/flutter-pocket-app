import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// Disk + memory cached network still; optional placeholder icon.
class PocketNetworkImage extends StatelessWidget {
  const PocketNetworkImage({
    super.key,
    required this.url,
    required this.size,
    this.fit = BoxFit.contain,
    this.placeholder,
  });

  final String url;
  final double size;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final mem = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return CachedNetworkImage(
      imageUrl: url,
      width: size,
      height: size,
      fit: fit,
      memCacheWidth: mem,
      memCacheHeight: mem,
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (context, _) => placeholder ?? const SizedBox.shrink(),
      errorWidget: (context, _, __) =>
          placeholder ?? const Icon(Icons.broken_image_outlined),
    );
  }
}

bool isPlaceholderExerciseImageUrl(String? url) {
  final u = url?.trim() ?? '';
  if (u.isEmpty) return false;
  return u.contains('placehold.co');
}