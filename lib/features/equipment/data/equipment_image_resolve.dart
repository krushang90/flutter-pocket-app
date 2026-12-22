import '../../../core/widgets/pocket_network_image.dart';
import 'home_equipment_catalog.dart';

export '../../../core/widgets/pocket_network_image.dart'
    show isPlaceholderExerciseImageUrl;

/// Prefer Nest `image_url`; no bundled assets.
({String? networkUrl}) resolveEquipmentImage(CatalogItem item) {
  final net = item.imageUrl?.trim();
  if (net != null && net.isNotEmpty && !isPlaceholderExerciseImageUrl(net)) {
    return (networkUrl: net);
  }
  return (networkUrl: null);
}