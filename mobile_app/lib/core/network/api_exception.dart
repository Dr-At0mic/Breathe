import 'package:dio/dio.dart';

/// Wrapper for API errors.
class ApiException implements Exception {
  ApiException({
    this.message,
    this.statusCode,
    this.originalError,
  });

  factory ApiException.fromDio(DioException e) {
    final statusCode = e.response?.statusCode;
    final data = e.response?.data;
    String? message;
    if (data is Map && data['message'] != null) {
      message = data['message'] as String?;
    }
    message ??= e.message ?? 'Network error';
    return ApiException(
      message: message,
      statusCode: statusCode,
      originalError: e,
    );
  }

  final String? message;
  final int? statusCode;
  final dynamic originalError;

  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;

  @override
  String toString() => 'ApiException: $message (statusCode: $statusCode)';
}
