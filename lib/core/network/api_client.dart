import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/api_endpoints.dart';
import '../storage/token_store.dart';

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(tokenStore: ref.watch(tokenStoreProvider));
});

class ApiClient {
  ApiClient({
    required this.tokenStore,
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConfig.baseUrl,
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 30),
                headers: {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                responseType: ResponseType.json,
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await tokenStore.readToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          options.headers['Accept'] = 'application/json';
          handler.next(options);
        },
        onResponse: (response, handler) {
          final data = response.data;
          if (data is String) {
            final lower = data.toLowerCase();
            if (lower.contains('<!doctype html') || lower.contains('<html')) {
              handler.reject(
                DioException(
                  requestOptions: response.requestOptions,
                  response: response,
                  type: DioExceptionType.badResponse,
                  error: ApiFailure(
                    'Something went wrong. Try again.',
                    statusCode: response.statusCode,
                    endpoint: response.requestOptions.path,
                  ),
                ),
              );
              return;
            }
          }
          handler.next(response);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStore tokenStore;

  Dio get raw => _dio;

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _dio.get<T>(path, queryParameters: queryParameters);
  }

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Duration? receiveTimeout,
  }) {
    return _dio.post<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: receiveTimeout == null
          ? null
          : Options(receiveTimeout: receiveTimeout),
    );
  }

  Future<Response<T>> patch<T>(String path, {Object? data}) {
    return _dio.patch<T>(path, data: data);
  }

  Future<Response<T>> put<T>(String path, {Object? data}) {
    return _dio.put<T>(path, data: data);
  }

  Future<Response<T>> delete<T>(String path) {
    return _dio.delete<T>(path);
  }
}

/// Thrown when API/network fails — surface to user; do not invent fake data.
class ApiFailure implements Exception {
  ApiFailure(
    this.message, {
    this.statusCode,
    this.endpoint,
    this.code,
  });

  final String message;
  final int? statusCode;
  final String? endpoint;
  /// Nest structured error code when present (e.g. HALF_SKIP_WARNING).
  final String? code;

  @override
  String toString() =>
      'ApiFailure(${statusCode ?? '-'} $endpoint${code != null ? ' $code' : ''}): $message';
}
