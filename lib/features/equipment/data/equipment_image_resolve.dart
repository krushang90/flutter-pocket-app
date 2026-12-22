import 'home_equipment_catalog.dart';

/// Static catalog slug → bundled filename (when they differ).
const _slugAliases = <String, String>{
  'bicycle': 'bicycle-machine',
  'elliptical': 'elliptical-machine',
  'leg-press-45': '45deg-leg-press',
  'skierg': 'skierg-pull',
  'rowing': 'rowing-machine',
  'pec-deck': 'pec-deck-machine',
  'abduction': 'abduction-machine',
  'adduction': 'adduction-machine',
  'ab-coaster': 'ab-coaster-crunch',
  'hip-thrust': 'hip-thrust-machine',
  'standing-glute-kickback': 'standing-glute-kickback-machine',
  'seated-calf': 'seated-calf-raises-machine',
  'standing-calf': 'standing-calf-raise-machine',
  'horizontal-calf': 'horizontal-calf-extension-machine',
  'chest-press-plate': 'chest-press-plate-loaded',
  'incline-chest-press-plate': 'incline-chest-press-plate-loaded',
  'overhead-press-plate': 'overhead-press-plate-loaded',
  'lat-pulldown-plate': 'lat-pulldown-plate-loaded',
  'chest-supported-row-plate': 'chest-supported-row-plate-loaded',
  'pull-over-plate': 'pull-over-machine-plate-loaded',
  'lying-chest-press': 'lying-chest-press-machine',
  'bent-arm-pec-deck': 'bent-arm-pec-deck-machine',
  'supported-dip': 'supported-dip-machine',
  't-bar-rowing': 't-bar-rowing-machine',
  'preacher-curl': 'preacher-curl-machine',
  'triceps-press': 'triceps-press-machine',
  'twister': 'twister-machine',
  'ankle-cable': 'ankle-cable-attachment',
  'dip-pullup-belt': 'dip-pull-up-belt',
  'leg-curl-ext-combo': 'leg-curl-extension-combo',
  'multi-hip-abductor': 'multiple-hip-abductor-machine',
};

/// Bodyweight / stretch titles → nearest equipment still (bundled webp).
const _exerciseFileHints = <String, String>{
  'ab machine': 'ab-machine',
  'russian twist': 'twister-machine',
  'dumbbell': 'dumbbells',
  'kettlebell': 'kettlebells',
  'medicine ball': 'medicine-ball',
  'crunch': 'ab-coaster-crunch',
  'sit-up': 'situp-bench',
  'situp': 'situp-bench',
  'plank': 'fitball',
  'stretch': 'stick',
  'oblique': 'ab-machine',
  'lumbar': 'back-extension',
};

/// Prefer bundled asset; Nest URL is secondary.
({String? networkUrl, String? assetPath}) resolveEquipmentImage(
  CatalogItem item,
) {
  final net = item.imageUrl?.trim();
  final networkUrl = (net != null && net.isNotEmpty) ? net : null;
  final assetPath = equipmentAssetPathFor(item);
  return (networkUrl: networkUrl, assetPath: assetPath);
}

/// Resolve `assets/equipment/{file}.webp` for a catalog row.
String? equipmentAssetPathFor(CatalogItem item) {
  // 1) Basename from Nest image_url (most reliable — matches Storage filenames).
  final fromUrl = _assetFromImageUrl(item.imageUrl);
  if (fromUrl != null) return fromUrl;

  // 2) Legacy slug id (benches_bars_rack__flat_bench → flat-bench).
  final legacy = EquipmentCatalogRegistry.legacyIdFor(item.id) ?? item.id;
  final fromLegacy = _assetFromSlug(_slugFromCatalogId(legacy));
  if (fromLegacy != null) return fromLegacy;

  // 3) Name-derived slug + aliases.
  final fromName = _assetFromSlug(_slugFromName(item.name));
  if (fromName != null) return fromName;

  return null;
}

/// Cardio / synthetic ids → local asset (same rules).
String? cardioAssetForId(String id, {String? imageUrl, String? name}) {
  final fromUrl = _assetFromImageUrl(imageUrl);
  if (fromUrl != null) return fromUrl;

  if (id == 'cardio__exercise_bike') {
    return 'assets/equipment/bicycle-machine.webp';
  }

  final fromId = _assetFromSlug(_slugFromCatalogId(id));
  if (fromId != null) return fromId;

  if (name != null && name.trim().isNotEmpty) {
    return _assetFromSlug(_slugFromName(name));
  }
  return null;
}

String? _assetFromImageUrl(String? imageUrl) {
  final raw = imageUrl?.trim() ?? '';
  if (raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  final segment = uri != null && uri.pathSegments.isNotEmpty
      ? uri.pathSegments.last
      : raw.split('/').last;
  final file = segment.split('?').first.trim();
  if (!file.toLowerCase().endsWith('.webp') &&
      !file.toLowerCase().endsWith('.png') &&
      !file.toLowerCase().endsWith('.jpg') &&
      !file.toLowerCase().endsWith('.jpeg')) {
    return null;
  }
  return 'assets/equipment/$file';
}

String _slugFromCatalogId(String id) {
  final raw = id.contains('__') ? id.split('__').last : id;
  return raw.replaceAll('_', '-').toLowerCase().trim();
}

String _slugFromName(String name) {
  var s = name.trim().toLowerCase();
  s = s.replaceAll('°', 'deg');
  s = s.replaceAll('*', 'deg');
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  s = s.replaceAll(RegExp(r'-+'), '-');
  s = s.replaceAll(RegExp(r'^-|-$'), '');
  return s;
}

String? _assetFromSlug(String slug) {
  if (slug.isEmpty) return null;
  final aliased = _slugAliases[slug] ?? slug;
  return 'assets/equipment/$aliased.webp';
}

/// True for demo placeholder figures — prefer bundled equipment stills.
bool isPlaceholderExerciseImageUrl(String? url) {
  final u = url?.trim() ?? '';
  if (u.isEmpty) return false;
  return u.contains('placehold.co');
}

/// Exercise title → equipment webp (e.g. "AB Machine", "Cable … Pec Deck").
String? equipmentAssetForExerciseName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return null;

  final catalog = findCatalogItemByName(trimmed);
  if (catalog != null) return equipmentAssetPathFor(catalog);

  final slug = _slugFromName(trimmed);
  final direct = _assetFromSlug(slug);
  if (direct != null) return direct;

  final lower = trimmed.toLowerCase();
  for (final entry in _slugAliases.entries) {
    final phrase = entry.key.replaceAll('-', ' ');
    if (lower.contains(phrase)) {
      return _assetFromSlug(entry.value);
    }
  }

  var bestLen = 0;
  String? bestPath;
  for (final entry in _slugAliases.entries) {
    final fileSlug = entry.value;
    final phrase = fileSlug.replaceAll('-', ' ');
    if (phrase.length <= bestLen) continue;
    if (lower.contains(phrase)) {
      bestLen = phrase.length;
      bestPath = _assetFromSlug(fileSlug);
    }
  }
  if (bestPath != null) return bestPath;

  for (final entry in _exerciseFileHints.entries) {
    if (lower.contains(entry.key)) {
      final p = _assetFromSlug(entry.value);
      if (p != null) return p;
    }
  }

  final words = lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').split(' ');
  for (var len = words.length; len >= 1; len--) {
    for (var i = 0; i <= words.length - len; i++) {
      final chunk = words.sublist(i, i + len).join('-');
      final p = _assetFromSlug(chunk);
      if (p != null) return p;
    }
  }
  return null;
}
