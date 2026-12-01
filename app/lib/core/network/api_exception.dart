import 'dart:convert';

import 'package:dio/dio.dart';

/// Mirrors the server's error codes (server/src/core/errors.ts).
enum ApiErrorCode {
  validationFailed('VALIDATION_FAILED'),
  unauthenticated('UNAUTHENTICATED'),
  tokenExpired('TOKEN_EXPIRED'),
  invalidCredentials('INVALID_CREDENTIALS'),
  emailTaken('EMAIL_TAKEN'),
  invalidCode('INVALID_CODE'), // wrong / expired emailed code
  emailNotVerified('EMAIL_NOT_VERIFIED'),
  forbidden('FORBIDDEN'),
  featureLocked('FEATURE_LOCKED'),
  limitReached('LIMIT_REACHED'),
  notFound('NOT_FOUND'),
  conflict('CONFLICT'),
  rateLimited('RATE_LIMITED'),
  internal('INTERNAL'),
  network('NETWORK'), // client-side only: no response at all
  unknown('UNKNOWN');

  const ApiErrorCode(this.wire);
  final String wire;

  static ApiErrorCode fromWire(String? value) =>
      ApiErrorCode.values.firstWhere((c) => c.wire == value, orElse: () => ApiErrorCode.unknown);
}

class ApiException implements Exception {
  const ApiException(this.code, {this.status, this.message, this.details});

  final ApiErrorCode code;
  final int? status;
  final String? message;
  final Object? details;

  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    if (response == null) return const ApiException(ApiErrorCode.network);
    // plain-text requests (CSV export) receive their JSON error body as a string
    final body = response.data is String ? _tryDecode(response.data as String) : response.data;
    if (body is Map<String, dynamic> && body['error'] is Map<String, dynamic>) {
      final err = body['error'] as Map<String, dynamic>;
      return ApiException(
        ApiErrorCode.fromWire(err['code'] as String?),
        status: response.statusCode,
        message: err['message'] as String?,
        details: err['details'],
      );
    }
    return ApiException(ApiErrorCode.unknown, status: response.statusCode);
  }

  static Object? _tryDecode(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() => 'ApiException(${code.wire}, $status, $message)';
}
