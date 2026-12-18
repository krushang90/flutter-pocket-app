import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/catalog_api.dart';
import '../../equipment/data/home_equipment_catalog.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(ref.watch(catalogApiProvider));
});

typedef CatalogChoice = ({String value, String label});

class CatalogOptions {
  const CatalogOptions({
    this.goals = const [],
    this.planTypes = const [],
    this.sessionMinutes = const [],
  });

  final List<CatalogChoice> goals;
  final List<CatalogChoice> planTypes;
  final List<int> sessionMinutes;

  bool get isEmpty =>
      goals.isEmpty && planTypes.isEmpty && sessionMinutes.isEmpty;
}

typedef HelpQuestion = ({String q, String a, String? open});
typedef HelpTopic = ({String title, List<HelpQuestion> questions});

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

  /// Hard GET /catalog/options (no static fallback).
  Future<CatalogOptions> fetchOptions() async {
    if (!apiConfigured) return const CatalogOptions();
    final raw = await _api.fetchOptions();
    return CatalogOptions(
      goals: _choicesFrom(raw['goals']),
      planTypes: _choicesFrom(raw['plan_types']),
      sessionMinutes: _intsFrom(raw['session_minutes']),
    );
  }

  /// Hard GET /catalog/goals — prefer [fetchOptions] when available.
  Future<List<CatalogChoice>> fetchGoalOptions() async {
    if (!apiConfigured) return const [];
    final rows = await _api.fetchGoals();
    return _choicesFrom(rows);
  }

  /// Soft GET /catalog/goals — empty when route missing or API unset.
  Future<List<CatalogChoice>> fetchGoalOptionsSoft() async {
    if (!apiConfigured) return const [];
    try {
      final rows = await _api.fetchGoalsSoft();
      return _choicesFrom(rows);
    } catch (_) {
      return const [];
    }
  }

  Future<List<HelpTopic>> fetchHelpTopics() async {
    if (!apiConfigured) return const [];
    final rows = await _api.fetchHelp();
    return helpTopicsFromApiRows(rows);
  }

  List<String> _labels(List<Map<String, dynamic>> rows) {
    final out = <String>[];
    for (final row in rows) {
      final label = catalogItemLabel(row);
      if (label.isNotEmpty) out.add(label);
    }
    return out;
  }

  List<CatalogChoice> _choicesFrom(dynamic raw) {
    if (raw is! List) return const [];
    final out = <CatalogChoice>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final value =
          '${row['code'] ?? row['value'] ?? row['id'] ?? ''}'.trim();
      final label = catalogItemLabel(row);
      if (value.isEmpty) continue;
      out.add((value: value, label: label.isEmpty ? value : label));
    }
    return out;
  }

  List<int> _intsFrom(dynamic raw) {
    if (raw is! List) return const [];
    final out = <int>[];
    for (final item in raw) {
      final n = item is int ? item : int.tryParse('$item');
      if (n != null && n > 0) out.add(n);
    }
    return out;
  }
}

List<HelpTopic> helpTopicsFromApiRows(List<Map<String, dynamic>> rows) {
  final out = <HelpTopic>[];
  for (final row in rows) {
    final title = '${row['title'] ?? row['name'] ?? row['code'] ?? ''}'.trim();
    if (title.isEmpty) continue;
    final answersRaw = row['help_answers'] ?? row['questions'] ?? row['items'];
    final questions = <HelpQuestion>[];
    if (answersRaw is List) {
      for (final a in answersRaw.whereType<Map>()) {
        final map = Map<String, dynamic>.from(a);
        final q = '${map['question'] ?? map['q'] ?? map['title'] ?? ''}'.trim();
        final ans = '${map['answer'] ?? map['a'] ?? map['body'] ?? ''}'.trim();
        if (q.isEmpty) continue;
        final open = '${map['open'] ?? map['open_label'] ?? map['cta'] ?? ''}'
            .trim();
        questions.add((q: q, a: ans, open: open.isEmpty ? null : open));
      }
    }
    out.add((title: title, questions: questions));
  }
  return out;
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
    final imageUrl = '${row['image_url'] ?? ''}'.trim();
    final item = CatalogItem(
      id: id,
      name: name,
      categoryId: categoryId,
      gymFixed: row['gym_fixed'] == true,
      homeList: row['home_list'] == true,
      atGym: row['at_gym'] != false,
      imageUrl: imageUrl.isEmpty ? null : imageUrl,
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
