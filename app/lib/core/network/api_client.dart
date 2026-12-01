import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/env.dart';
import '../l10n/locale_controller.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

/// Thin wrapper over Dio: unwraps `{ data }`, maps errors to [ApiException],
/// attaches the bearer token + Accept-Language, and transparently refreshes expired tokens.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required TokenStorage tokens,
    required String Function() localeCode,
    required void Function() onSessionExpired,
  }) : _dio = Dio(
          BaseOptions(
            baseUrl: '$baseUrl/v1',
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 20),
            contentType: Headers.jsonContentType,
          ),
        ) {
    _dio.interceptors.add(
      _AuthInterceptor(
        dio: _dio,
        refreshDio: Dio(BaseOptions(baseUrl: '$baseUrl/v1', contentType: Headers.jsonContentType)),
        tokens: tokens,
        localeCode: localeCode,
        onSessionExpired: onSessionExpired,
      ),
    );
  }

  final Dio _dio;

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get<dynamic>(path, queryParameters: query));

  Future<T> post<T>(String path, {Object? body}) => _send(() => _dio.post<dynamic>(path, data: body));

  Future<T> patch<T>(String path, {Object? body}) => _send(() => _dio.patch<dynamic>(path, data: body));

  Future<T> put<T>(String path, {Object? body}) => _send(() => _dio.put<dynamic>(path, data: body));

  Future<T> delete<T>(String path) => _send(() => _dio.delete<dynamic>(path));

  /// A non-JSON body (e.g. a CSV export). Errors still map to [ApiException].
  Future<String> getText(String path, {Map<String, dynamic>? query}) async {
    try {
      final response =
          await _dio.get<String>(path, queryParameters: query, options: Options(responseType: ResponseType.plain));
      return response.data ?? '';
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Returns the `data` field of the envelope (null for 204 / empty bodies).
  Future<T> _send<T>(Future<Response<dynamic>> Function() request) async {
    try {
      final body = (await request()).data;
      return (body is Map<String, dynamic> ? body['data'] : null) as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

class _AuthInterceptor extends QueuedInterceptor {
  _AuthInterceptor({
    required this.dio,
    required this.refreshDio,
    required this.tokens,
    required this.localeCode,
    required this.onSessionExpired,
  });

  final Dio dio;
  final Dio refreshDio;
  final TokenStorage tokens;
  final String Function() localeCode;
  final void Function() onSessionExpired;

  static const _retriedFlag = 'retried';

  /// Auth calls made without a session. Others under /auth (verify email, delete account) need the token.
  static const _publicAuthPaths = {
    '/auth/login',
    '/auth/register',
    '/auth/social',
    '/auth/providers',
    '/auth/refresh',
    '/auth/logout',
    '/auth/password/forgot',
    '/auth/password/reset',
  };

  static bool _isPublic(String path) => _publicAuthPaths.contains(path);

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    options.headers['Accept-Language'] = localeCode();
    final current = await tokens.read();
    if (current != null && !_isPublic(options.path)) {
      options.headers['Authorization'] = 'Bearer ${current.accessToken}';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final isAuthCall = _isPublic(err.requestOptions.path);
    final alreadyRetried = err.requestOptions.extra[_retriedFlag] == true;
    if (err.response?.statusCode != 401 || isAuthCall || alreadyRetried) {
      return handler.next(err);
    }

    final current = await tokens.read();
    if (current == null) return handler.next(err);

    try {
      final res = await refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': current.refreshToken},
      );
      final fresh = AuthTokens.fromJson(res.data!['data'] as Map<String, dynamic>);
      await tokens.write(fresh);

      final retry = err.requestOptions
        ..headers['Authorization'] = 'Bearer ${fresh.accessToken}'
        ..extra[_retriedFlag] = true;
      handler.resolve(await dio.fetch<dynamic>(retry));
    } on DioException {
      await tokens.clear();
      onSessionExpired();
      handler.next(err);
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    baseUrl: Env.apiUrl,
    tokens: ref.watch(tokenStorageProvider),
    localeCode: () => ref.read(effectiveLocaleProvider).languageCode,
    // read lazily inside the callback — avoids a provider dependency cycle with auth
    onSessionExpired: () => ref.read(sessionExpiredProvider.notifier).state++,
  );
});

/// Incremented whenever the refresh token is rejected; the auth controller listens and signs out.
final sessionExpiredProvider = StateProvider<int>((ref) => 0);
