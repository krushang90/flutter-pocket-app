import 'package:dio/dio.dart';

import 'api_client.dart';

ApiFailure mapDioToApiFailure(Object error, {String? endpoint}) {
  if (error is ApiFailure) return error;
  if (error is DioException) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    String message = error.message ?? 'Network request failed';
    String? code;
    if (data is Map) {
      // Prefer Nest `message` over generic `error: "Bad Request"`.
      final extracted = _extractApiMessage(data);
      if (extracted != null && extracted.isNotEmpty) {
        message = extracted;
      }
      final nested = data['error'];
      if (nested is Map) {
        code = nested['code']?.toString();
        final nestedMsg = _coerceMessageField(nested['message']);
        if (nestedMsg != null && nestedMsg.isNotEmpty) {
          message = nestedMsg;
        }
      }
      code ??= data['code']?.toString();
      // Nest BadRequestException({ code, message }) often lands as message map.
      if (data['message'] is Map) {
        final msgMap = Map<String, dynamic>.from(data['message'] as Map);
        final mapMsg = _coerceMessageField(msgMap['message']);
        if (mapMsg != null && mapMsg.isNotEmpty) {
          message = mapMsg;
        }
        code ??= msgMap['code']?.toString();
      }
    } else if (data is String && data.isNotEmpty) {
      message = sanitizeApiMessage(data);
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      message = 'The request timed out. Check your connection and try again.';
    } else if (error.type == DioExceptionType.connectionError) {
      message = 'Could not reach Pocket. Check your connection and try again.';
    } else if (status == 401) {
      message = 'Please sign in again.';
    } else if (status == 403) {
      message = 'You do not have access to this.';
    } else if (status == 404) {
      message = 'This page is not available right now.';
    }
    return ApiFailure(
      sanitizeApiMessage(message),
      statusCode: status,
      endpoint: endpoint,
      code: code,
    );
  }
  return ApiFailure(sanitizeApiMessage(error.toString()), endpoint: endpoint);
}

/// Nest often returns `{ error: "Bad Request", message: "real reason" | [...] }`.
String? _extractApiMessage(Map data) {
  final fromMessage = _coerceMessageField(data['message']);
  if (fromMessage != null && fromMessage.isNotEmpty) {
    final lower = fromMessage.toLowerCase();
    if (lower != 'bad request' && lower != 'request failed') {
      return fromMessage;
    }
  }
  final errorField = data['error'];
  if (errorField is Map) {
    return _coerceMessageField(errorField['message']) ??
        _coerceMessageField(errorField['error']);
  }
  final fromError = _coerceMessageField(errorField);
  if (fromError != null &&
      fromError.isNotEmpty &&
      fromError.toLowerCase() != 'bad request') {
    return fromError;
  }
  // Fall back to generic only when nothing better exists.
  return fromMessage ?? fromError;
}

String? _coerceMessageField(dynamic raw) {
  if (raw == null) return null;
  if (raw is String) return raw.trim();
  if (raw is List) {
    final parts = <String>[
      for (final item in raw)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
    if (parts.isEmpty) return null;
    return parts.join('\n');
  }
  if (raw is Map) {
    final nested = raw['message'] ?? raw['error'];
    return _coerceMessageField(nested) ?? raw.toString();
  }
  final text = '$raw'.trim();
  return text.isEmpty ? null : text;
}

/// Never dump Next.js HTML / huge payloads into Flutter UI.
String sanitizeApiMessage(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return 'Request failed';
  final lower = trimmed.toLowerCase();
  if (lower.contains('<!doctype html') ||
      lower.contains('<html') ||
      lower.contains('/_next/') ||
      lower.contains('<head>')) {
    return 'Something went wrong. Try again.';
  }
  if (trimmed.length > 180) {
    return '${trimmed.substring(0, 177)}...';
  }
  return trimmed;
}

/// Member-facing error text. Never dumps endpoint paths or exception types.
String memberFacingError(
  Object? error, [
  String fallback = 'Could not load this. Try again.',
]) {
  if (error == null) return fallback;
  if (error is ApiFailure) {
    final msg = sanitizeApiMessage(error.message);
    return msg.isEmpty || msg == 'Request failed' ? fallback : msg;
  }
  final msg = sanitizeApiMessage(error.toString());
  if (msg.startsWith('ApiFailure(')) return fallback;
  return msg;
}
