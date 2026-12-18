import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/catalog_api.dart';
import '../../equipment/data/home_equipment_catalog.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(ref.watch(catalogApiProvider));
});

class CatalogRepository {
  CatalogRepository(this._api);

  final CatalogApi _api;

  bool get apiConfigured => ApiConfig.baseUrl.isNotEmpty;

  Future<List<CatalogCategory>> fetchEquipmentCategories() async {
    if (!apiConfigured) return const [];
    final rows = await _api.fetchEquipment();
    return equipmentCategoriesFromApiRows(rows);
  }

  Future<List<String>> fetchInjuryLabels() async {
    if (!apiConfigured) return const [];
    final rows = await _api.fetchInjuries();
    return _labels(rows);
  }

  Future<List<String>> fetchMedicalLabels() async {
    if (!apiConfigured) return const [];
    final rows = await _api.fetchMedical();
    return _labels(rows);
  }

  /// Soft GET /catalog/goals — empty when route missing or API unset.
  Future<List<({String value, String label})>> fetchGoalOptionsSoft() async {
    if (!apiConfigured) return const [];
    try {
      final rows = await _api.fetchGoalsSoft();
      final out = <({String value, String label})>[];
      for (final row in rows) {
        final value =
            '${row['code'] ?? row['value'] ?? row['id'] ?? ''}'.trim();
        final label = catalogItemLabel(row);
        if (value.isEmpty) continue;
        out.add((value: value, label: label.isEmpty ? value : label));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  List<String> _labels(List<Map<String, dynamic>> rows) {
    final out = <String>[];
    for (final row in rows) {
      final label = catalogItemLabel(row);
      if (label.isNotEmpty) out.add(label);
    }
    return out;
  }
}

List<CatalogCategory> equipmentCategoriesFromApiRows(
  List<Map<String, dynamic>> rows,
) {
  final byCategory = <String, List<CatalogItem>>{};
  final gymFixed = <String>{};
  final legacyIdsByUuid = <String, String>{};

  for (final row in rows) {
    final id = '${row['id'] ?? ''}'.trim();
    final name = catalogItemLabel(row);
    if (id.isEmpty || name.isEmpty) continue;

    final legacy = findCatalogItemByName(name);
    final categoryId = _equipmentCategoryId(row, legacy?.categoryId);
    final item = CatalogItem(
      id: id,
      name: name,
      categoryId: categoryId,
      gymFixed: row['gym_fixed'] == true,
      homeList: row['home_list'] == true,
      atGym: row['at_gym'] != false,
    );
    byCategory.putIfAbsent(categoryId, () => []).add(item);
    if (item.gymFixed) gymFixed.add(id);
    if (legacy != null) legacyIdsByUuid[id] = legacy.id;
  }

  final categories = <CatalogCategory>[];
  for (final entry in byCategory.entries) {
    categories.add(
      CatalogCategory(
        id: entry.key,
        label: canvasGroupTitle(entry.key),
        items: entry.value,
      ),
    );
  }
  categories.sort((a, b) => a.label.compareTo(b.label));

  EquipmentCatalogRegistry.replace(
    categories: categories,
    gymFixedIds: gymFixed,
    legacyIdByApiId: legacyIdsByUuid,
  );
  return categories;
}

String _equipmentCategoryId(Map<String, dynamic> row, String? legacyCategory) {
  if (row['is_cardio'] == true) return 'cardio';
  if (row['is_accessory'] == true) return 'accessories';
  if (legacyCategory != null && legacyCategory.isNotEmpty) {
    return legacyCategory;
  }
  final group = row['equipment_groups'];
  if (group is Map) {
    final code = group['code']?.toString();
    if (code != null && code.isNotEmpty) return code;
  }
  return 'benches_bars_rack';
}