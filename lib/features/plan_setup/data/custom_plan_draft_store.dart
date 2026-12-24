import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local-only custom design draft until the user taps Save plan (no Nest PUT).
class CustomPlanDraftStore {
  CustomPlanDraftStore([SharedPreferences? prefs]) : _prefs = prefs;

  SharedPreferences? _prefs;

  static String areaFromPlanName(String name) {
    final n = name.toLowerCase();
    if (n.contains('upper')) return 'upper_body';
    if (n.contains('lower')) return 'lower_body';
    return 'full_body';
  }

  String _key(String area) => 'pocket_custom_draft_$area';

  static const _pendingKey = 'pocket_custom_pending_save';

  Future<SharedPreferences> _ensure() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  /// Stable string for dirty comparison (days + sorted picks per day).
  static String snapshot({
    required int days,
    required Map<int, Set<String>> picks,
  }) {
    final ordered = picks.keys.toList()..sort();
    final rows = <String>[];
    for (final day in ordered) {
      if (day < 1 || day > days) continue;
      final labels = [...(picks[day] ?? const <String>{})]..sort();
      rows.add('$day:${labels.join('|')}');
    }
    return '$days;${rows.join(';')}';
  }

  Future<Map<String, dynamic>?> load(String area) async {
    final prefs = await _ensure();
    final raw = prefs.getString(_key(area));
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map) return Map<String, dynamic>.from(map);
    } catch (_) {}
    return null;
  }

  Future<void> save({
    required String area,
    required String planName,
    required int days,
    required Map<int, Set<String>> picks,
  }) async {
    final prefs = await _ensure();
    final payload = <String, dynamic>{
      'area': area,
      'name': planName,
      'days': days,
      'picks': {
        for (final e in picks.entries)
          '${e.key}': [...e.value]..sort(),
      },
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
    await prefs.setString(_key(area), jsonEncode(payload));
  }

  Future<void> clear(String area) async {
    final prefs = await _ensure();
    await prefs.remove(_key(area));
  }

  /// Unsaved Custom design waiting for Replace / Build my plan consent.
  Future<void> savePending(Map<String, dynamic> plan) async {
    final prefs = await _ensure();
    await prefs.setString(_pendingKey, jsonEncode(plan));
  }

  Future<Map<String, dynamic>?> loadPending() async {
    final prefs = await _ensure();
    final raw = prefs.getString(_pendingKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map) return Map<String, dynamic>.from(map);
    } catch (_) {}
    return null;
  }

  Future<void> clearPending() async {
    final prefs = await _ensure();
    await prefs.remove(_pendingKey);
  }

  static Map<int, Set<String>> picksFromDraft(Map<String, dynamic> draft) {
    final out = <int, Set<String>>{};
    final raw = draft['picks'];
    if (raw is Map) {
      for (final entry in raw.entries) {
        final day = int.tryParse('${entry.key}') ?? 0;
        final labels = entry.value;
        if (day >= 1 && labels is List) {
          out[day] = {for (final label in labels) '$label'};
        }
      }
    }
    return out;
  }
}