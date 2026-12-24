import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/api_endpoints.dart';
import 'api_client.dart';
import 'api_exception_mapper.dart';

final catalogApiProvider = Provider<CatalogApi>((ref) {
  return CatalogApi(ref.watch(apiClientProvider));
});

/// Public catalog routes (`GET /catalog/*`).
class CatalogApi {
  CatalogApi(this._api);

  final ApiClient _api;

  Future<List<Map<String, dynamic>>> _fetchList(String path) async {
    try {
      final res = await _api.get<dynamic>(path);
      return parseCatalogList(res.data);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<List<Map<String, dynamic>>> fetchEquipment() =>
      _fetchList(ApiEndpoints.catalogEquipment);

  Future<Map<String, dynamic>> fetchEquipmentUi() async {
    try {
      final res = await _api.get<dynamic>(ApiEndpoints.catalogEquipmentUi);
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.catalogEquipmentUi);
    }
  }

  Future<List<Map<String, dynamic>>> fetchExercises({String? gender}) {
    final path = (gender == null || gender.trim().isEmpty)
        ? ApiEndpoints.catalogExercises
        : '${ApiEndpoints.catalogExercises}?gender=${Uri.encodeQueryComponent(gender.trim())}';
    return _fetchList(path);
  }

  Future<Map<String, dynamic>> fetchBodyMap() async {
    try {
      final res = await _api.get<dynamic>(ApiEndpoints.catalogBodyMap);
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.catalogBodyMap);
    }
  }

  Future<List<Map<String, dynamic>>> fetchInjuries() =>
      _fetchList(ApiEndpoints.catalogInjuries);

  Future<List<Map<String, dynamic>>> fetchMedical() =>
      _fetchList(ApiEndpoints.catalogMedical);

  Future<List<Map<String, dynamic>>> fetchHelp() =>
      _fetchList(ApiEndpoints.catalogHelp);

  Future<List<Map<String, dynamic>>> fetchGoals() =>
      _fetchList(ApiEndpoints.catalogGoals);

  /// Soft optional — returns empty list on 404 (endpoint may not exist yet).
  Future<List<Map<String, dynamic>>> fetchGoalsSoft() async {
    try {
      return await fetchGoals();
    } on ApiFailure catch (e) {
      if (e.statusCode == 404) return const [];
      rethrow;
    }
  }

  Future<Map<String, dynamic>> fetchContent() async {
    try {
      final res = await _api.get<dynamic>(ApiEndpoints.catalogContent);
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.catalogContent);
    }
  }

  Future<List<Map<String, dynamic>>> fetchVoiceTopics() =>
      _fetchList(ApiEndpoints.catalogVoiceTopics);

  Future<List<Map<String, dynamic>>> fetchMuscles() =>
      _fetchList(ApiEndpoints.catalogMuscles);

  Future<List<Map<String, dynamic>>> fetchPartnerGyms() =>
      _fetchList(ApiEndpoints.catalogPartnerGyms);

  /// Nest `GET /catalog/options` — goals, plan_types, session_minutes, etc.
  Future<Map<String, dynamic>> fetchOptions() async {
    try {
      final res = await _api.get<dynamic>(ApiEndpoints.catalogOptions);
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return <String, dynamic>{};
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: ApiEndpoints.catalogOptions);
    }
  }
}

/// Parses `{ ok, items: [...] }`, a raw list, or `{ items: [...] }`.
List<Map<String, dynamic>> parseCatalogList(dynamic data) {
  if (data is List) {
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  if (data is Map) {
    final map = Map<String, dynamic>.from(data);
    final items = map['items'] ?? map['data'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}

String catalogItemLabel(Map<String, dynamic> row) {
  for (final key in const ['name', 'title', 'label', 'question']) {
    final v = row[key];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return '';
}