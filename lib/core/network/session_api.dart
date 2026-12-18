import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/api_endpoints.dart';
import 'api_client.dart';
import 'api_exception_mapper.dart';

final sessionApiProvider = Provider<SessionApi>((ref) {
  return SessionApi(ref.watch(apiClientProvider));
});

/// Pocket Nest session routes (`/sessions/*`).
class SessionApi {
  SessionApi(this._api);

  final ApiClient _api;

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _get(String path) async {
    try {
      final res = await _api.get<dynamic>(path);
      final data = res.data;
      if (data is String) {
        throw ApiFailure(
          sanitizeApiMessage(data),
          statusCode: res.statusCode,
          endpoint: path,
        );
      }
      return _asMap(data);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<Map<String, dynamic>> _post(
    String path, {
    Object? data,
  }) async {
    try {
      final res = await _api.post<dynamic>(path, data: data);
      final body = res.data;
      if (body is String) {
        throw ApiFailure(
          sanitizeApiMessage(body),
          statusCode: res.statusCode,
          endpoint: path,
        );
      }
      return _asMap(body);
    } catch (e) {
      throw mapDioToApiFailure(e, endpoint: path);
    }
  }

  Future<Map<String, dynamic>> startSession([Map<String, dynamic>? body]) =>
      _post(ApiEndpoints.sessionsStart, data: body ?? const <String, dynamic>{});

  Future<Map<String, dynamic>> fetchTodaySession() =>
      _get(ApiEndpoints.sessionsToday);

  Future<Map<String, dynamic>> fetchWeekSessions() =>
      _get(ApiEndpoints.sessionsWeek);

  Future<Map<String, dynamic>> startReturnSession([
    Map<String, dynamic>? body,
  ]) =>
      _post(
        ApiEndpoints.sessionsReturnStart,
        data: body ?? const <String, dynamic>{},
      );

  Future<Map<String, dynamic>> completeSession(
    String sessionId, [
    Map<String, dynamic>? body,
  ]) =>
      _post(
        ApiEndpoints.sessionComplete(sessionId),
        data: body ?? const <String, dynamic>{},
      );

  Future<Map<String, dynamic>> skipExercise(
    String sessionId, [
    Map<String, dynamic>? body,
  ]) =>
      _post(
        ApiEndpoints.sessionSkip(sessionId),
        data: body ?? const <String, dynamic>{},
      );

  Future<Map<String, dynamic>> swapExercise(
    String sessionId, [
    Map<String, dynamic>? body,
  ]) =>
      _post(
        ApiEndpoints.sessionSwap(sessionId),
        data: body ?? const <String, dynamic>{},
      );

  Future<Map<String, dynamic>> logSet(
    String sessionId, [
    Map<String, dynamic>? body,
  ]) =>
      _post(
        ApiEndpoints.sessionLog(sessionId),
        data: body ?? const <String, dynamic>{},
      );
}
