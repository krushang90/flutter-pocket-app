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

  Future<Map<String, dynamic>> pauseSession(String sessionId) =>
      _post(ApiEndpoints.sessionPause(sessionId));

  Future<Map<String, dynamic>> recordCheckIn(String answer) =>
      _post(ApiEndpoints.sessionsCheckIn, data: {'answer': answer});

  Future<Map<String, dynamic>> resolveMiss({
    required int dayIndex,
    required bool shift,
  }) =>
      _post(
        ApiEndpoints.sessionsMissResolve,
        data: {'day_index': dayIndex, 'shift': shift},
      );

  Future<Map<String, dynamic>> skipExercise(
    String sessionId,
    String sessionExerciseId, {
    bool confirmHalf = false,
  }) =>
      _post(
        ApiEndpoints.sessionExerciseSkip(sessionId, sessionExerciseId),
        data: confirmHalf ? {'confirm_half': true} : const <String, dynamic>{},
      );

  Future<Map<String, dynamic>> fetchSwapOptions(
    String sessionId,
    String sessionExerciseId,
  ) =>
      _get(ApiEndpoints.sessionExerciseSwapOptions(sessionId, sessionExerciseId));

  Future<Map<String, dynamic>> swapExercise(
    String sessionId,
    String sessionExerciseId, {
    required String reason,
    String? exerciseId,
  }) =>
      _post(
        ApiEndpoints.sessionExerciseSwap(sessionId, sessionExerciseId),
        data: {
          'reason': reason,
          if (exerciseId != null && exerciseId.isNotEmpty)
            'exercise_id': exerciseId,
        },
      );

  Future<Map<String, dynamic>> redoExercise(
    String sessionId,
    String sessionExerciseId,
  ) =>
      _post(ApiEndpoints.sessionExerciseRedo(sessionId, sessionExerciseId));

  Future<Map<String, dynamic>> logSet(
    String sessionId,
    String sessionExerciseId, {
    required List<Map<String, dynamic>> sets,
    String? outcome,
  }) =>
      _post(
        ApiEndpoints.sessionExerciseLog(sessionId, sessionExerciseId),
        data: {
          'sets': sets,
          if (outcome != null) 'outcome': outcome,
        },
      );
}
