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
      final nested = data['error'];
      if (nested is Map) {
        message = '${nested['message'] ?? nested['error'] ?? message}';
        code = nested['code']?.toString();
      } else {
        message = '${data['error'] ?? data['message'] ?? message}';
        code = data['code']?.toString();
      }
      // Nest BadRequestException({ code, message }) often lands as message map.
      if (data['message'] is Map) {
        final msgMap = Map<String, dynamic>.from(data['message'] as Map);
        message = '${msgMap['message'] ?? message}';
        code ??= msgMap['code']?.toString();
      }
    } else if (data is String && data.isNotEmpty) {
      message = sanitizeApiMessage(data);
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      message = 'API timeout. Check network or ask for backend help.';
    } else if (error.type == DioExceptionType.connectionError) {
      message = 'Cannot reach API. Check URL/network or ask for backend help.';
    } else if (status == 401) {
      message =
          'Unauthorized. Request a new OTP and try again.';
    } else if (status == 403) {
      message = 'Forbidden — account entitlements check karo.';
    } else if (status == 404) {
      message = 'Not found on API.';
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

/// Never dump Next.js HTML / huge payloads into Flutter UI.
String sanitizeApiMessage(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return 'Request failed';
  final lower = trimmed.toLowerCase();
  if (lower.contains('<!doctype html') ||
      lower.contains('<html') ||
      lower.contains('/_next/') ||
      lower.contains('<head>')) {
    return 'API ne HTML page return ki (JSON nahi). Route/auth check karo.';
  }
  if (trimmed.length > 180) {
    return '${trimmed.substring(0, 177)}...';
  }
  return trimmed;
}
