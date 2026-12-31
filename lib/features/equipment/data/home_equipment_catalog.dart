// Equipment catalog from GET /catalog/equipment-ui; rules from app_content equipment.ui.

import '../../../core/constants/api_endpoints.dart';
import 'equipment_ui_rules.dart';

typedef CatalogCategoryId = String;

class CatalogItem {
  const CatalogItem({
    required this.id,
    required this.name,
    required this.categoryId,
    this.catalogSlug,
    this.gymFixed = false,
    this.homeList = false,
    this.atGym = true,
    this.imageUrl,
  });

  final String id;
  final String name;
  final CatalogCategoryId categoryId;
  /// Legacy slug from Nest (`category__item`) for canvas rules.
  final String? catalogSlug;
  final bool gymFixed;
  final bool homeList;
  final bool atGym;
  final String? imageUrl;
}

abstract final class EquipmentCatalogRegistry {
  static List<CatalogCategory> _apiCategories = const [];
  static Set<String> _gymFixedIds = {};
  static Map<String, String> _slugByApiId = {};
  static Map<String, String> _apiIdBySlug = {};

  static void replace({
    required List<CatalogCategory> categories,
    Set<String>? gymFixedIds,
    Map<String, String>? slugByApiId,
  }) {
    _apiCategories = categories;
    _gymFixedIds = gymFixedIds ?? {};
    _slugByApiId = slugByApiId ?? {};
    _apiIdBySlug = {
      for (final e in _slugByApiId.entries) e.value: e.key,
    };
  }

  static void clear() {
    _apiCategories = const [];
    _gymFixedIds = {};
    _slugByApiId = {};
    _apiIdBySlug = {};
  }

  static String? apiIdForLegacy(String legacyOrSlug) {
    final resolved = resolveCatalogItemId(legacyOrSlug);
    if (_apiIdBySlug.containsKey(resolved)) return _apiIdBySlug[resolved];
    for (final cat in _apiCategories) {
      for (final item in cat.items) {
        if (item.id == resolved) return item.id;
        if (item.catalogSlug == resolved) return item.id;
      }
    }
    return null;
  }

  static String? legacyIdFor(String apiOrLegacyId) =>
      _slugByApiId[apiOrLegacyId] ??
      (apiOrLegacyId.contains('__') ? apiOrLegacyId : null);

  static bool get usesLiveCatalog => ApiConfig.baseUrl.isNotEmpty;

  static List<CatalogCategory> get activeCategories {
    if (!usesLiveCatalog) return const [];
    return _apiCategories;
  }

  static Set<String> get gymFixedIds => _gymFixedIds;
}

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
  final String? id;

  Map<String, dynamic> toApiJson() => {
        'name': name,
        'category': category,
        'notes': notes,
        if (id != null && id!.isNotEmpty) 'id': id,
        if (id != null && id!.isNotEmpty) 'equipment_item_id': id,
      };
}

String resolveCatalogItemId(String id) =>
    EquipmentUiRegistry.rules.catalogIdAliases[id] ?? id;

CatalogItem? _findInCatalog(List<CatalogCategory> catalog, String id) {
  for (final cat in catalog) {
    for (final item in cat.items) {
      if (item.id == id) return item;
      if (item.catalogSlug == id) return item;
    }
  }
  return null;
}

CatalogItem? findCatalogItem(String id) {
  final resolved = resolveCatalogItemId(id);
  final apiHit = EquipmentCatalogRegistry.apiIdForLegacy(resolved);
  final searchId = apiHit ?? resolved;
  return _findInCatalog(EquipmentCatalogRegistry.activeCategories, searchId);
}

CatalogItem? findCatalogItemByName(String name) {
  final target = _normalizeEquipmentName(name);
  if (target.isEmpty) return null;
  for (final cat in EquipmentCatalogRegistry.activeCategories) {
    for (final item in cat.items) {
      if (_normalizeEquipmentName(item.name) == target) return item;
    }
  }
  return null;
}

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
  final item = findCatalogItem(id);
  if (item != null) return item.gymFixed;
  return EquipmentCatalogRegistry.gymFixedIds.contains(resolveCatalogItemId(id));
}

List<String> applyAlsoTickIds(Iterable<String> ids) {
  final out = ids.map(resolveCatalogItemId).toSet();
  for (final pair in EquipmentUiRegistry.rules.alsoTick) {
    if (pair.length >= 2 && out.contains(pair[0])) {
      out.add(pair[1]);
    }
  }
  return out.toList();
}

List<String> withGymFixedIds(Iterable<String> ids, {bool placeIsGym = true}) {
  final out = ids.map((id) => catalogSelectionId(id)).toSet();
  if (placeIsGym) {
    out.addAll(EquipmentCatalogRegistry.gymFixedIds);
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

List<CatalogCategory> _activeCatalog() =>
    EquipmentCatalogRegistry.activeCategories;

List<String> _resolveSlugList(Iterable<String> slugs) =>
    resolveCatalogSelectionIds(slugs);

List<String> get canvasHomeEquipmentIds => _resolveSlugList(
      EquipmentUiRegistry.rules.canvasHomeEquipmentIds,
    );

List<String> get canvasGymBenchIds => _resolveSlugList(
      EquipmentUiRegistry.rules.canvasGymBenchIds,
    );

List<String> get canvasGymCableIds => _resolveSlugList(
      EquipmentUiRegistry.rules.canvasGymCableIds,
    );

List<String> get canvasGymCardioVisibleIds => _resolveSlugList(
      EquipmentUiRegistry.rules.canvasGymCardioVisibleIds,
    );

List<String> get gymUsualCardioIds => _resolveSlugList(
      EquipmentUiRegistry.rules.gymUsualCardioIds,
    );

Set<String> get gymFixedItemIds => EquipmentCatalogRegistry.gymFixedIds;

List<String> get canvasMachineCategoryIds =>
    EquipmentUiRegistry.rules.canvasMachineCategoryIds;

String catalogSelectionId(String id) => findCatalogItem(id)?.id ?? id;

List<String> resolveCatalogSelectionIds(Iterable<String> ids) {
  return [for (final id in ids) catalogSelectionId(id)];
}

List<String> gymUsualMachineIds() {
  final catalog = _activeCatalog();
  final counts = EquipmentUiRegistry.rules.canvasMachineUsualCounts;
  return [
    for (final catId in canvasMachineCategoryIds)
      ...catalog
          .where((cat) => cat.id == catId)
          .expand((cat) => cat.items)
          .take(counts[catId] ?? 0)
          .map((item) => item.id),
  ];
}

List<String> gymUsualEquipmentIds() {
  return resolveCatalogSelectionIds([
    ...canvasGymBenchIds,
    ...canvasGymCableIds,
    for (final item in _activeCatalog()
        .where((cat) => cat.id == 'barbells_dumbbells')
        .expand((cat) => cat.items))
      item.id,
    ...gymUsualMachineIds(),
  ]);
}

String canvasGroupTitle(String categoryId) {
  final titles = EquipmentUiRegistry.rules.groupTitles;
  return titles[categoryId] ?? categoryId.toUpperCase();
}

bool isCardioEquipmentId(String id) {
  final raw = id.trim();
  if (raw.isEmpty) return false;
  if (raw.startsWith('cardio__')) return true;
  final item = findCatalogItem(raw);
  if (item?.categoryId == 'cardio') return true;
  final slug = item?.catalogSlug ?? EquipmentCatalogRegistry.legacyIdFor(raw);
  return slug != null && slug.startsWith('cardio__');
}

bool isAccessoryEquipmentId(String id) =>
    findCatalogItem(id)?.categoryId == 'accessories';

/// Strength groups for the signup equipment step, without cardio (own step)
/// and accessories. At home only `home_list` items show, plus any item an
/// older unfinished signup already ticked.
List<CatalogCategory> signupEquipmentGroups({
  required bool gym,
  required Iterable<String> selectedIds,
}) {
  const order = [
    'benches_bars_rack',
    'cables',
    'barbells_dumbbells',
    'chest',
    'shoulders',
    'back',
    'arms',
    'abs',
    'glutes',
    'legs',
  ];
  final selected = selectedIds.toSet();
  final homeOrder = canvasHomeEquipmentIds;
  int homeRank(CatalogItem item) {
    final i = homeOrder.indexOf(item.id);
    return i < 0 ? homeOrder.length : i;
  }

  final byId = {
    for (final cat in _activeCatalog())
      if (cat.id != 'cardio' && cat.id != 'accessories') cat.id: cat.items,
  };
  return [
    for (final id in {...order.where(byId.containsKey), ...byId.keys})
      CatalogCategory(
        id: id,
        label: canvasGroupTitle(id),
        items: gym
            ? byId[id]!
            : ([
                for (final item in byId[id]!)
                  if (item.homeList || selected.contains(item.id)) item,
              ]..sort((a, b) => homeRank(a).compareTo(homeRank(b)))),
      ),
  ].where((group) => group.items.isNotEmpty).toList();
}

/// Groups on Plan Setup > My Equipment, cardio last. Accessories are hidden.
List<CatalogCategory> planEquipmentGroups() {
  const order = [
    'benches_bars_rack',
    'cables',
    'barbells_dumbbells',
    'chest',
    'shoulders',
    'back',
    'arms',
    'abs',
    'glutes',
    'legs',
    'cardio',
  ];
  final byId = {
    for (final cat in _activeCatalog())
      if (cat.id != 'accessories' && cat.items.isNotEmpty) cat.id: cat.items,
  };
  return [
    for (final id in {...order.where(byId.containsKey), ...byId.keys})
      CatalogCategory(id: id, label: canvasGroupTitle(id), items: byId[id]!),
  ];
}

/// How many of [ids] the member can see on My Equipment.
int visibleEquipmentCount(Iterable<String> ids) {
  final picked = ids.toSet();
  return planEquipmentGroups()
      .expand((group) => group.items)
      .where((item) => picked.contains(item.id))
      .length;
}

bool equipmentListHasStrength(Iterable<String> ids) {
  for (final raw in ids) {
    final id = raw.trim();
    if (id.isEmpty) continue;
    final item = findCatalogItem(id);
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
    for (final cat in _activeCatalog())
      if (cat.id != 'cardio' && cat.id != 'accessories') ...cat.items,
  ];
}

/// Nest group code → Flutter canvas category id.
String uiCategoryFromEquipmentRow(Map<String, dynamic> row) {
  if (row['is_cardio'] == true) return 'cardio';
  if (row['is_accessory'] == true) return 'accessories';
  final group = row['equipment_groups'];
  final g = group is List && group.isNotEmpty
      ? Map<String, dynamic>.from(group.first as Map)
      : group is Map
          ? Map<String, dynamic>.from(group)
          : <String, dynamic>{};
  final code = '${g['code'] ?? ''}'.toLowerCase();
  const map = {
    'benches_bars_rack': 'benches_bars_rack',
    'cables': 'cables',
    'chest_machines': 'chest',
    'shoulder_machines': 'shoulders',
    'shoulders_machines': 'shoulders',
    'back_machines': 'back',
    'arm_machines': 'arms',
    'abs_machines': 'abs',
    'glute_machines': 'glutes',
    'leg_machines': 'legs',
    'barbells_and_dumbbells': 'barbells_dumbbells',
    'barbells_dumbbells': 'barbells_dumbbells',
    'weights': 'barbells_dumbbells',
    'cardio': 'cardio',
    'accessories': 'accessories',
  };
  if (map.containsKey(code)) return map[code]!;
  if (code.contains('chest')) return 'chest';
  if (code.contains('shoulder')) return 'shoulders';
  if (code.contains('back')) return 'back';
  if (code.contains('arm')) return 'arms';
  if (code.contains('abs')) return 'abs';
  if (code.contains('glute')) return 'glutes';
  if (code.contains('leg')) return 'legs';
  if (code.contains('cable')) return 'cables';
  if (code.contains('dumbbell') || code.contains('barbell')) {
    return 'barbells_dumbbells';
  }
  if (code.contains('bench') || code.contains('rack')) {
    return 'benches_bars_rack';
  }
  return code.isNotEmpty ? code : 'benches_bars_rack';
}