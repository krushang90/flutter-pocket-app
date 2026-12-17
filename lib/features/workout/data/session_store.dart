import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/active_session.dart';

final workoutSessionStoreProvider = Provider<WorkoutSessionStore>((ref) {
  return WorkoutSessionStore();
});

class WorkoutSessionStore {
  static const _key = 'pocket_active_workout_session_v1';

  Future<ActiveSession?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return ActiveSession.fromJson(map);
      if (map is Map) {
        return ActiveSession.fromJson(Map<String, dynamic>.from(map));
      }
    } catch (_) {}
    return null;
  }

  Future<void> save(ActiveSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(session.toJson()));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
