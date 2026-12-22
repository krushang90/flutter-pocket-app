// Equipment catalog — static fallback for offline dev; live data from GET /catalog/equipment.

import '../../../core/constants/api_endpoints.dart';

typedef CatalogCategoryId = String;

class CatalogItem {
  const CatalogItem({
    required this.id,
    required this.name,
    required this.categoryId,
    this.gymFixed = false,
    this.homeList = false,
    this.atGym = true,
    this.imageUrl,
  });

  final String id;
  final String name;
  final CatalogCategoryId categoryId;
  final bool gymFixed;
  final bool homeList;
  final bool atGym;
  /// Public Supabase Storage URL from Nest `equipment_items.image_url`.
  final String? imageUrl;
}

/// Live catalog from API (when [ApiConfig.baseUrl] is set).
abstract final class EquipmentCatalogRegistry {
  static List<CatalogCategory> _apiCategories = const [];
  static Set<String> _gymFixedIds = {};
  static Map<String, String> _legacyIdByApiId = {};

  static void replace({
    required List<CatalogCategory> categories,
    Set<String>? gymFixedIds,
    Map<String, String>? legacyIdByApiId,
  }) {
    _apiCategories = categories;
    _gymFixedIds = gymFixedIds ?? {};
    _legacyIdByApiId = legacyIdByApiId ?? {};
  }

  static void clear() {
    _apiCategories = const [];
    _gymFixedIds = {};
    _legacyIdByApiId = {};
  }

  static String? apiIdForLegacy(String legacyId) {
    for (final entry in _legacyIdByApiId.entries) {
      if (entry.value == legacyId) return entry.key;
    }
    return null;
  }

  /// Nest UUID → static catalog slug id (for local asset filenames).
  static String? legacyIdFor(String apiOrLegacyId) =>
      _legacyIdByApiId[apiOrLegacyId] ??
      (apiOrLegacyId.contains('__') ? apiOrLegacyId : null);

  static bool get usesLiveCatalog => ApiConfig.baseUrl.isNotEmpty;

  static List<CatalogCategory> get activeCategories {
    if (!usesLiveCatalog) return const [];
    return _apiCategories;
  }

  static Set<String> get gymFixedIds {
    if (!usesLiveCatalog) return gymFixedItemIds.toSet();
    if (_gymFixedIds.isNotEmpty) return _gymFixedIds;
    return gymFixedItemIds.toSet();
  }
}

/// API-loaded categories only (empty until [EquipmentCatalogRegistry.replace] runs).
List<CatalogCategory> get equipmentCatalogForUi =>
    EquipmentCatalogRegistry.activeCategories;

const connectApiUrlMessage =
    'Could not load this list. Check your connection and try again.';

class CatalogCategory {
  const CatalogCategory({
    required this.id,
    required this.label,
    required this.items,
  });

  final CatalogCategoryId id;
  final String label;
  final List<CatalogItem> items;
}

class EquipmentPersistRow {
  const EquipmentPersistRow({
    required this.name,
    required this.category,
    this.notes,
    this.id,
  });

  final String name;
  final String category;
  final String? notes;
  /// Nest `equipment_items.id` UUID when live catalog is loaded.
  final String? id;

  Map<String, dynamic> toApiJson() => {
        'name': name,
        'category': category,
        'notes': notes,
        if (id != null && id!.isNotEmpty) 'id': id,
        if (id != null && id!.isNotEmpty) 'equipment_item_id': id,
      };
}

CatalogItem _item(CatalogCategoryId categoryId, String slug, String name) {
  return CatalogItem(
    id: '${categoryId}__$slug',
    name: name,
    categoryId: categoryId,
  );
}

const catalogIdAliases = <String, String>{
  'benches_bars_rack__back_extension_machine': 'glutes__back_extension_machine',
  'benches_bars_rack__ghd_machine': 'legs__ghd_machine',
};

const gymFixedItemIds = <String>[
  'benches_bars_rack__pull_up_bar',
  'accessories__olympic_plate',
];

const alsoTickIds = <String, String>{
  'cables__crossover_cable': 'cables__adjustable_cable_station',
  'benches_bars_rack__adjustable_bench':
      'benches_bars_rack__incline_bench_press_rack',
};

final List<CatalogCategory> homeEquipmentCatalog = [
  CatalogCategory(
    id: 'benches_bars_rack',
    label: 'Benches, Bars, Rack',
    items: [
      _item('benches_bars_rack', 'flat_bench', 'Flat Bench'),
      _item('benches_bars_rack', 'adjustable_bench', 'Adjustable Bench'),
      _item('benches_bars_rack', 'seated_bench', 'Seated Bench'),
      _item('benches_bars_rack', 'bench_press_rack', 'Bench Press Rack'),
      _item('benches_bars_rack', 'incline_bench_press_rack',
          'Incline Bench Press Rack'),
      _item('benches_bars_rack', 'decline_bench_press_rack',
          'Decline Bench Press Rack'),
      _item('benches_bars_rack', 'shoulder_press_rack', 'Shoulder Press Rack'),
      _item('benches_bars_rack', 'scott_bench', 'Scott Bench'),
      _item('benches_bars_rack', 'smith_machine', 'Smith Machine'),
      _item('benches_bars_rack', 'pull_up_bar', 'Pull Up Bar'),
      _item('benches_bars_rack', 'dip_parallel_bar', 'Dip (Parallel) Bar'),
      _item('benches_bars_rack', 'squat_rack', 'Squat Rack'),
      _item('benches_bars_rack', 'back_extension', 'Back Extension'),
      _item('benches_bars_rack', 'situp_bench', 'Situp Bench'),
    ],
  ),
  CatalogCategory(
    id: 'cables',
    label: 'Cables',
    items: [
      _item('cables', 'crossover_cable', 'Crossover Cable'),
      _item('cables', 'lat_pulldown_cable', 'Lat Pulldown Cable'),
      _item('cables', 'row_cable', 'Row Cable'),
      _item('cables', 'adjustable_cable_station', 'Adjustable Cable Station'),
    ],
  ),
  CatalogCategory(
    id: 'chest',
    label: 'Chest Machines',
    items: [
      _item('chest', 'chest_press_plate', 'Chest Press Plate Loaded'),
      _item('chest', 'incline_chest_press_plate',
          'Incline Chest Press Plate Loaded'),
      _item('chest', 'chest_press_selector', 'Chest Press Selector'),
      _item('chest', 'bent_arm_pec_deck', 'Bent Arm Pec Deck Machine'),
      _item('chest', 'pec_deck', 'Pec Deck Machine'),
      _item('chest', 'supported_dip', 'Supported Dip Machine'),
      _item('chest', 'pull_over_plate', 'Pull Over Machine Plate Loaded'),
      _item('chest', 'lying_chest_press', 'Lying Chest Press Machine'),
    ],
  ),
  CatalogCategory(
    id: 'shoulders',
    label: 'Shoulders Machines',
    items: [
      _item('shoulders', 'overhead_press_plate', 'Overhead Press Plate Loaded'),
      _item('shoulders', 'overhead_press_selector', 'Overhead Press Selector'),
      _item('shoulders', 'multi_shoulder_press', 'Multi Shoulder Press'),
    ],
  ),
  CatalogCategory(
    id: 'back',
    label: 'Back Machines',
    items: [
      _item('back', 'lat_pulldown_plate', 'Lat Pulldown Plate Loaded'),
      _item('back', 'chest_supported_row_plate',
          'Chest Supported Row Plate Loaded'),
      _item('back', 'select_seated_row', 'Select Seated Row'),
      _item('back', 't_bar_rowing', 'T Bar Rowing Machine'),
    ],
  ),
  CatalogCategory(
    id: 'arms',
    label: 'Arm Machines',
    items: [
      _item('arms', 'preacher_curl', 'Preacher Curl Machine'),
      _item('arms', 'triceps_press', 'Triceps Press Machine'),
      _item('arms', 'multi_forearm_machine', 'Multi Forearm Machine'),
    ],
  ),
  CatalogCategory(
    id: 'abs',
    label: 'Abs Machines',
    items: [
      _item('abs', 'ab_machine', 'Ab Machine'),
      _item('abs', 'ab_coaster', 'Ab Coaster Crunch'),
      _item('abs', 'twister', 'Twister Machine'),
    ],
  ),
  CatalogCategory(
    id: 'glutes',
    label: 'Glute Machines',
    items: [
      _item('glutes', 'hip_thrust', 'Hip Thrust Machine'),
      _item('glutes', 'abduction', 'Abduction Machine'),
      _item('glutes', 'standing_glute_kickback',
          'Standing Glute Kickback Machine'),
      _item('glutes', 'back_extension_machine', 'Back Extension Machine'),
    ],
  ),
  CatalogCategory(
    id: 'legs',
    label: 'Leg Machines',
    items: [
      _item('legs', 'leg_press_45', '45° Leg Press'),
      _item('legs', 'leg_press_selector', 'Leg Press Selector'),
      _item('legs', 'vertical_leg_press', 'Vertical Leg Press'),
      _item('legs', 'power_squat', 'Power Squat'),
      _item('legs', 'hack_squat', 'Hack Squat'),
      _item('legs', 'belt_squat_machine', 'Belt Squat Machine'),
      _item('legs', 'sissy_squat_machine', 'Sissy Squat Machine'),
      _item('legs', 'leg_extension', 'Leg Extension'),
      _item('legs', 'seated_leg_curl', 'Seated leg Curl Machine'),
      _item('legs', 'lying_leg_curl', 'Lying Leg Curl Machine'),
      _item('legs', 'leg_curl_ext_combo', 'Leg Curl/Extension Combo'),
      _item('legs', 'adduction', 'Adduction Machine'),
      _item('legs', 'multi_hip_abductor', 'Multiple Hip Abductor Machine'),
      _item('legs', 'seated_calf', 'Seated Calf Raises Machine'),
      _item('legs', 'standing_calf', 'Standing Calf Raise Machine'),
      _item('legs', 'horizontal_calf', 'Horizontal Calf Extension Machine'),
      _item('legs', 'ghd_machine', 'GHD Machine'),
    ],
  ),
  CatalogCategory(
    id: 'cardio',
    label: 'Cardio',
    items: [
      _item('cardio', 'treadmill', 'Treadmill'),
      _item('cardio', 'bicycle', 'Bicycle Machine'),
      _item('cardio', 'elliptical', 'Elliptical Machine'),
      _item('cardio', 'step_machine', 'Step Machine'),
      _item('cardio', 'rowing', 'Rowing Machine'),
      _item('cardio', 'stair_climber', 'Stair Climber'),
      _item('cardio', 'skierg', 'SkiErg Pull'),
      _item('cardio', 'horizontal_cycle', 'Horizontal Cycle'),
    ],
  ),
  CatalogCategory(
    id: 'barbells_dumbbells',
    label: 'Barbells & Dumbbells',
    items: [
      _item('barbells_dumbbells', 'olympic_barbell', 'Olympic Barbell'),
      _item('barbells_dumbbells', 'ez_bar', 'EZ Bar'),
      _item('barbells_dumbbells', 'h_bar', 'H Bar'),
      _item('barbells_dumbbells', 'trap_bar', 'Trap Bar'),
      _item('barbells_dumbbells', 'dumbbells', 'Dumbbells'),
      _item('barbells_dumbbells', 'kettlebells', 'Kettlebells'),
    ],
  ),
  CatalogCategory(
    id: 'accessories',
    label: 'Accessories',
    items: [
      _item('accessories', 'ab_wheel', 'Ab Wheel'),
      _item('accessories', 'fitball', 'Fitball'),
      _item('accessories', 'resistance_bands', 'Resistance Bands'),
      _item('accessories', 'pull_up_bands', 'Pull Up Bands'),
      _item('accessories', 'glute_bands', 'Glute Bands'),
      _item('accessories', 'ankle_weights', 'Ankle Weights'),
      _item('accessories', 'ankle_cable', 'Ankle Cable Attachment'),
      _item('accessories', 'dip_pullup_belt', 'Dip/Pull Up Belt'),
      _item('accessories', 'trx', 'TRX'),
      _item('accessories', 'olympic_plate', 'Olympic Plate'),
      _item('accessories', 'push_up_bars', 'Push Up Bars'),
      _item('accessories', 'medicine_ball', 'Medicine Ball'),
      _item('accessories', 'landmine', 'Landmine'),
      _item('accessories', 'hand_gripper', 'Hand Gripper'),
      _item('accessories', 'battle_rope', 'Battle Rope'),
      _item('accessories', 'rope', 'Rope'),
      _item('accessories', 'bosu_ball', 'Bosu Ball'),
      _item('accessories', 'expander', 'Expander'),
      _item('accessories', 'stick', 'Stick'),
      _item('accessories', 'plyo_box', 'Plyo Box'),
      _item('accessories', 'fitness_stepper', 'Fitness Stepper'),
      _item('accessories', 'jump_rope', 'Jump Rope'),
      _item('accessories', 'sled_push', 'Sled Push'),
      _item('accessories', 'sledge_hammer', 'Sledge Hammer'),
    ],
  ),
];

String resolveCatalogItemId(String id) => catalogIdAliases[id] ?? id;

CatalogItem? _findInCatalog(List<CatalogCategory> catalog, String id) {
  for (final cat in catalog) {
    for (final item in cat.items) {
      if (item.id == id) return item;
    }
  }
  return null;
}

CatalogItem? findCatalogItem(String id) {
  final resolved = resolveCatalogItemId(id);
  if (EquipmentCatalogRegistry.usesLiveCatalog) {
    final live = _findInCatalog(EquipmentCatalogRegistry.activeCategories, resolved);
    if (live != null) return live;
    final apiId = EquipmentCatalogRegistry.apiIdForLegacy(resolved);
    if (apiId != null) {
      return _findInCatalog(EquipmentCatalogRegistry.activeCategories, apiId);
    }
    return null;
  }
  return _findInCatalog(homeEquipmentCatalog, resolved);
}

CatalogItem? findCatalogItemByName(String name) {
  final target = _normalizeEquipmentName(name);
  if (target.isEmpty) return null;
  for (final cat in homeEquipmentCatalog) {
    for (final item in cat.items) {
      if (_normalizeEquipmentName(item.name) == target) return item;
    }
  }
  return null;
}

/// Nest may use `45*` / `45°` / extra spaces — normalize for matching.
String _normalizeEquipmentName(String name) {
  var s = name.trim().toLowerCase();
  s = s.replaceAll('°', 'deg');
  s = s.replaceAll('*', 'deg');
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  return s;
}

String equipmentApiCategory(CatalogCategoryId categoryId) {
  switch (categoryId) {
    case 'barbells_dumbbells':
      return 'weights';
    case 'cables':
    case 'chest':
    case 'shoulders':
    case 'back':
    case 'arms':
    case 'abs':
    case 'glutes':
    case 'legs':
    case 'benches_bars_rack':
      return 'machines';
    case 'cardio':
      return 'cardio';
    case 'accessories':
      return 'accessories';
    default:
      return 'other';
  }
}

bool isGymFixedItemId(String id) {
  final resolved = resolveCatalogItemId(id);
  if (EquipmentCatalogRegistry.usesLiveCatalog) {
    return EquipmentCatalogRegistry.gymFixedIds.contains(resolved);
  }
  return gymFixedItemIds.contains(resolved);
}

List<String> applyAlsoTickIds(Iterable<String> ids) {
  final out = ids.map(resolveCatalogItemId).toSet();
  for (final entry in alsoTickIds.entries) {
    if (out.contains(entry.key)) out.add(entry.value);
  }
  return out.toList();
}

List<String> withGymFixedIds(Iterable<String> ids, {bool placeIsGym = true}) {
  final out = ids.map(resolveCatalogItemId).toSet();
  if (placeIsGym) {
    out.addAll(gymFixedItemIds);
  }
  return applyAlsoTickIds(out);
}

List<EquipmentPersistRow> selectionToEquipmentRows(
  Iterable<String> catalogItemIds, {
  bool placeIsGym = true,
}) {
  final idSet = withGymFixedIds(catalogItemIds, placeIsGym: placeIsGym).toSet();
  final rows = <EquipmentPersistRow>[];
  for (final id in idSet) {
    final item = findCatalogItem(id);
    if (item == null) continue;
    rows.add(
      EquipmentPersistRow(
        id: item.id,
        name: item.name,
        category: equipmentApiCategory(item.categoryId),
        notes: isGymFixedItemId(item.id) ? 'Gym fixed' : null,
      ),
    );
  }
  return rows;
}

const canvasHomeEquipmentIds = <String>[
  'benches_bars_rack__flat_bench',
  'benches_bars_rack__adjustable_bench',
  'benches_bars_rack__seated_bench',
  'cables__lat_pulldown_cable',
  'cables__adjustable_cable_station',
  'barbells_dumbbells__dumbbells',
  'barbells_dumbbells__kettlebells',
  'legs__leg_extension',
  'legs__lying_leg_curl',
  'legs__seated_leg_curl',
];

const canvasHomeAccessoryIds = <String>[
  'accessories__olympic_plate',
  'accessories__stick',
  'accessories__fitness_stepper',
  'accessories__jump_rope',
];

const canvasGymBenchIds = <String>[
  'benches_bars_rack__flat_bench',
  'benches_bars_rack__adjustable_bench',
  'benches_bars_rack__seated_bench',
  'benches_bars_rack__smith_machine',
  'benches_bars_rack__pull_up_bar',
  'benches_bars_rack__squat_rack',
];

const canvasGymCableIds = <String>[
  'cables__crossover_cable',
  'cables__lat_pulldown_cable',
  'cables__adjustable_cable_station',
];

const canvasGymAccessoryIds = <String>[
  'accessories__ab_wheel',
  'accessories__fitball',
  'accessories__ankle_weights',
  'accessories__ankle_cable',
  'accessories__olympic_plate',
  'accessories__push_up_bars',
  'accessories__hand_gripper',
  'accessories__stick',
  'accessories__fitness_stepper',
  'accessories__jump_rope',
];

const gymUsualCardioIds = <String>[
  'cardio__treadmill',
  'cardio__bicycle',
  'cardio__step_machine',
];

const canvasGymCardioVisibleIds = <String>[
  'cardio__treadmill',
  'cardio__bicycle',
  'cardio__step_machine',
  'cardio__elliptical',
  'cardio__rowing',
];

const canvasMachineTotals = <String, int>{
  'chest': 7,
  'shoulders': 4,
  'back': 4,
  'arms': 3,
  'abs': 3,
  'glutes': 4,
  'legs': 18,
};

const canvasMachineUsualCounts = <String, int>{
  'chest': 2,
  'shoulders': 1,
  'back': 0,
  'arms': 2,
  'abs': 2,
  'glutes': 1,
  'legs': 6,
};

List<CatalogCategory> _catalogForGymDefaults() {
  if (EquipmentCatalogRegistry.usesLiveCatalog) {
    return EquipmentCatalogRegistry.activeCategories;
  }
  return homeEquipmentCatalog;
}

List<String> gymUsualMachineIds() {
  final catalog = _catalogForGymDefaults();
  return [
    for (final id in canvasMachineCategoryIds)
      ...catalog
          .where((cat) => cat.id == id)
          .expand((cat) => cat.items)
          .take(canvasMachineUsualCounts[id] ?? 0)
          .map((item) => item.id),
  ];
}

/// Prefer live catalog UUID when a legacy slug maps to an API row.
String catalogSelectionId(String id) => findCatalogItem(id)?.id ?? id;

List<String> resolveCatalogSelectionIds(Iterable<String> ids) {
  return [for (final id in ids) catalogSelectionId(id)];
}

List<String> gymUsualEquipmentIds() {
  return resolveCatalogSelectionIds([
    ...canvasGymBenchIds,
    ...canvasGymCableIds,
    for (final item in _catalogForGymDefaults()
        .where((cat) => cat.id == 'barbells_dumbbells')
        .expand((cat) => cat.items))
      item.id,
    ...gymUsualMachineIds(),
    ...canvasGymAccessoryIds,
  ]);
}

String canvasMachineSummary(Iterable<String> selectedIds) {
  final selected = selectedIds.toSet();
  final parts = <String>[];
  var ticked = 0;
  var total = 0;
  for (final id in canvasMachineCategoryIds) {
    final items = _catalogForGymDefaults()
        .where((cat) => cat.id == id)
        .expand((cat) => cat.items)
        .toList();
    final count = items.where((item) => selected.contains(item.id)).length;
    final denom = canvasMachineTotals[id] ?? items.length;
    final shown = count > denom ? denom : count;
    ticked += shown;
    total += denom;
    final label = switch (id) {
      'arms' => 'Arm',
      'glutes' => 'Glute',
      'legs' => 'Leg',
      _ => '${id[0].toUpperCase()}${id.substring(1)}',
    };
    parts.add('$label $shown of $denom');
  }
  return '$ticked of $total|${parts.join(' · ')}';
}

const canvasMachineCategoryIds = <String>[
  'chest',
  'shoulders',
  'back',
  'arms',
  'abs',
  'glutes',
  'legs',
];

String canvasEquipmentLabel(CatalogItem item) {
  return switch (item.id) {
    'legs__leg_extension' => 'Seated leg Extension',
    'cardio__skierg' => 'SkiErg Machine',
    'cardio__horizontal_cycle' => 'Recumbent Machine',
    _ => item.name,
  };
}

String canvasGroupTitle(String categoryId) {
  return switch (categoryId) {
    'benches_bars_rack' => 'BENCHES, BARS, RACK',
    'cables' => 'CABLES',
    'barbells_dumbbells' => 'BARBELLS AND DUMBBELLS',
    'machines' => 'MACHINES',
    'accessories' => 'ACCESSORIES',
    'cardio' => 'CARDIO',
    _ => categoryId.toUpperCase(),
  };
}

/// True when the list includes a gym machine or free weight.
bool equipmentListHasStrength(Iterable<String> ids) {
  for (final raw in ids) {
    final id = raw.trim();
    if (id.isEmpty) continue;
    final item = findCatalogItem(id) ?? findCatalogItem(resolveCatalogItemId(id));
    if (item != null) {
      if (item.categoryId != 'cardio' && item.categoryId != 'accessories') {
        return true;
      }
      continue;
    }
    final lower = id.toLowerCase();
    if (lower.startsWith('cardio') ||
        lower.contains('accessor') ||
        lower.startsWith('accessories')) {
      continue;
    }
    return true;
  }
  return false;
}

List<CatalogItem> catalogItemsByIds(Iterable<String> ids) {
  final out = <CatalogItem>[];
  for (final id in ids) {
    final item = findCatalogItem(id);
    if (item != null) out.add(item);
  }
  return out;
}

List<CatalogItem> equipmentItemsExceptCardio() {
  return [
    for (final cat in _catalogForGymDefaults())
      if (cat.id != 'cardio' && cat.id != 'accessories') ...cat.items,
  ];
}
