import 'home_equipment_catalog.dart';

/// Resolve Nest network URL or bundled `assets/equipment/{slug}.webp`.
String? equipmentAssetPathFor(CatalogItem item) {
  final legacy = EquipmentCatalogRegistry.legacyIdFor(item.id) ?? item.id;
  final slug = legacy.contains('__')
      ? legacy.split('__').last.replaceAll('_', '-')
      : legacy.replaceAll('_', '-');
  if (slug.isEmpty) return null;
  return 'assets/equipment/$slug.webp';
}

/// Prefer Nest `imageUrl`; fall back to local webp by catalog slug.
({String? networkUrl, String? assetPath}) resolveEquipmentImage(
  CatalogItem item,
) {
  final net = item.imageUrl?.trim();
  if (net != null && net.isNotEmpty) {
    return (networkUrl: net, assetPath: equipmentAssetPathFor(item));
  }
  return (networkUrl: null, assetPath: equipmentAssetPathFor(item));
}

/// Map synthetic cardio id → local asset.
String? cardioAssetForId(String id) {
  switch (id) {
    case 'cardio__exercise_bike':
      return 'assets/equipment/bicycle-machine.webp';
    default:
      final slug = id.contains('__')
          ? id.split('__').last.replaceAll('_', '-')
          : id.replaceAll('_', '-');
      return 'assets/equipment/$slug.webp';
  }
}
