import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/catalog_api.dart';
import '../../equipment/data/equipment_ui_rules.dart';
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
    this.levelIntermediateAt = 65,
    this.levelAdvancedAt = 391,
    this.durationMinima = const {},
    this.countries = const [],
  });

  final List<CatalogChoice> goals;
  final List<CatalogChoice> planTypes;
  final List<int> sessionMinutes;
  final int levelIntermediateAt;
  final int levelAdvancedAt;
  final Map<String, int> durationMinima;
  final List<CatalogChoice> countries;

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
  final payload = await _api.fetchEquipmentUi();
    final rules = payload['rules'];
    if (rules is Map) {
      EquipmentUiRegistry.replace(
        EquipmentUiRules.fromJson(Map<String, dynamic>.from(rules)),
      );
    }
    final rows = payload['items'];
    if (rows is List) {
      return equipmentCategoriesFromApiRows(
        rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );
    }
    final fallback = await _api.fetchEquipment();
    return equipmentCategoriesFromApiRows(fallback);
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
      levelIntermediateAt: _positiveInt(raw['level_intermediate_at'], 65),
      levelAdvancedAt: _positiveInt(raw['level_advanced_at'], 391),
      durationMinima: _intMap(raw['duration_minima']),
      countries: _choicesFrom(raw['countries']),
    );
  }

  Future<List<Map<String, dynamic>>> fetchMuscles() async {
    if (!apiConfigured) return const [];
    return _api.fetchMuscles();
  }

  Future<List<Map<String, dynamic>>> fetchExercises() async {
    if (!apiConfigured) return const [];
    return _api.fetchExercises();
  }

  Future<List<Map<String, dynamic>>> fetchBodyMap() async {
    if (!apiConfigured) return const [];
    return _api.fetchBodyMap().then((payload) {
      final items = payload['items'];
      if (items is List) {
        return [
          for (final row in items.whereType<Map>())
            Map<String, dynamic>.from(row),
        ];
      }
      return const <Map<String, dynamic>>[];
    });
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

  Future<Map<String, String>> fetchContentMap() async {
    if (!apiConfigured) return const {};
    final payload = await _api.fetchContent();
    final nested = payload['content'];
    final map = nested is Map ? Map<String, dynamic>.from(nested) : payload;
    return {
      for (final e in map.entries)
        if ('${e.value}'.trim().isNotEmpty) e.key.toString(): '${e.value}'.trim(),
    };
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

  int _positiveInt(dynamic raw, int fallback) {
    final n = raw is int ? raw : int.tryParse('$raw');
    if (n != null && n > 0) return n;
    return fallback;
  }

  Map<String, int> _intMap(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, int>{};
    raw.forEach((key, value) {
      final n = value is int ? value : int.tryParse('$value');
      if (n != null && n > 0) out[key.toString()] = n;
    });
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
  final slugByApiId = <String, String>{};

  for (final row in rows) {
    final id = '${row['id'] ?? ''}'.trim();
    final name = catalogItemLabel(row);
    if (id.isEmpty || name.isEmpty) continue;

    final categoryId = uiCategoryFromEquipmentRow(row);
    final slug = '${row['catalog_slug'] ?? ''}'.trim();
    var imageUrl = '${row['image_url'] ?? ''}'.trim();
    if (imageUrl.isEmpty) {
      final path = '${row['image_path'] ?? ''}'.trim();
      if (path.startsWith('http://') || path.startsWith('https://')) {
        imageUrl = path;
      }
    }
    final item = CatalogItem(
      id: id,
      name: name,
      categoryId: categoryId,
      catalogSlug: slug.isEmpty ? null : slug,
      gymFixed: row['gym_fixed'] == true,
      homeList: row['home_list'] == true,
      atGym: row['at_gym'] != false,
      imageUrl: imageUrl.isEmpty ? null : imageUrl,
    );
    byCategory.putIfAbsent(categoryId, () => []).add(item);
    if (item.gymFixed) gymFixed.add(id);
    if (slug.isNotEmpty) slugByApiId[id] = slug;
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
    slugByApiId: slugByApiId,
  );
  return categories;
}
