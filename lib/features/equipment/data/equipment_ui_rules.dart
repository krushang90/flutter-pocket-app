import 'dart:convert';

/// Canvas / also-tick rules from Nest `app_content` key `equipment.ui`.
class EquipmentUiRules {
  const EquipmentUiRules({
    this.catalogIdAliases = const {},
    this.alsoTick = const [],
    this.canvasHomeEquipmentIds = const [],
    this.canvasHomeAccessoryIds = const [],
    this.canvasGymBenchIds = const [],
    this.canvasGymCableIds = const [],
    this.canvasGymAccessoryIds = const [],
    this.gymUsualCardioIds = const [],
    this.canvasGymCardioVisibleIds = const [],
    this.canvasMachineTotals = const {},
    this.canvasMachineUsualCounts = const {},
    this.canvasMachineCategoryIds = const [],
    this.equipmentLabels = const {},
    this.groupTitles = const {},
  });

  final Map<String, String> catalogIdAliases;
  final List<List<String>> alsoTick;
  final List<String> canvasHomeEquipmentIds;
  final List<String> canvasHomeAccessoryIds;
  final List<String> canvasGymBenchIds;
  final List<String> canvasGymCableIds;
  final List<String> canvasGymAccessoryIds;
  final List<String> gymUsualCardioIds;
  final List<String> canvasGymCardioVisibleIds;
  final Map<String, int> canvasMachineTotals;
  final Map<String, int> canvasMachineUsualCounts;
  final List<String> canvasMachineCategoryIds;
  final Map<String, String> equipmentLabels;
  final Map<String, String> groupTitles;

  static const empty = EquipmentUiRules();

  static EquipmentUiRules fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return empty;
    return EquipmentUiRules(
      catalogIdAliases: _strMap(json['catalog_id_aliases']),
      alsoTick: _pairList(json['also_tick']),
      canvasHomeEquipmentIds: _strList(json['canvas_home_equipment_ids']),
      canvasHomeAccessoryIds: _strList(json['canvas_home_accessory_ids']),
      canvasGymBenchIds: _strList(json['canvas_gym_bench_ids']),
      canvasGymCableIds: _strList(json['canvas_gym_cable_ids']),
      canvasGymAccessoryIds: _strList(json['canvas_gym_accessory_ids']),
      gymUsualCardioIds: _strList(json['gym_usual_cardio_ids']),
      canvasGymCardioVisibleIds: _strList(json['canvas_gym_cardio_visible_ids']),
      canvasMachineTotals: _intMap(json['canvas_machine_totals']),
      canvasMachineUsualCounts: _intMap(json['canvas_machine_usual_counts']),
      canvasMachineCategoryIds: _strList(json['canvas_machine_category_ids']),
      equipmentLabels: _strMap(json['equipment_labels']),
      groupTitles: _strMap(json['group_titles']),
    );
  }

  static EquipmentUiRules parseBody(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        return fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return empty;
  }

  static Map<String, String> _strMap(dynamic v) {
    if (v is! Map) return const {};
    return {
      for (final e in v.entries)
        '${e.key}': '${e.value}',
    };
  }

  static Map<String, int> _intMap(dynamic v) {
    if (v is! Map) return const {};
    final out = <String, int>{};
    v.forEach((key, value) {
      final n = value is int ? value : int.tryParse('$value');
      if (n != null) out['$key'] = n;
    });
    return out;
  }

  static List<String> _strList(dynamic v) {
    if (v is! List) return const [];
    return [for (final e in v) '$e'.trim()].where((s) => s.isNotEmpty).toList();
  }

  static List<List<String>> _pairList(dynamic v) {
    if (v is! List) return const [];
    final out = <List<String>>[];
    for (final row in v) {
      if (row is List) {
        out.add([for (final e in row) '$e']);
      }
    }
    return out;
  }
}

abstract final class EquipmentUiRegistry {
  static EquipmentUiRules _rules = EquipmentUiRules.empty;

  static EquipmentUiRules get rules => _rules;

  static void replace(EquipmentUiRules rules) {
    _rules = rules;
  }

  static void clear() {
    _rules = EquipmentUiRules.empty;
  }
}