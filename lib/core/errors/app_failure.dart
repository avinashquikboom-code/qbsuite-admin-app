import 'package:dio/dio.dart';

class AppFailure implements Exception {
  const AppFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  factory AppFailure.fromDio(DioException error) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    String? serverMsg;
    if (data is Map) {
      final raw = data['message'];
      if (raw is List && raw.isNotEmpty) {
        serverMsg = raw.join(', ');
      } else if (raw is String && raw.trim().isNotEmpty) {
        serverMsg = raw.trim();
      }
    }

    if (status == 401) {
      return AppFailure(
        serverMsg ?? 'Your session expired. Please sign in again.',
        statusCode: 401,
      );
    }
    if (status == 403) {
      return AppFailure(
        serverMsg ?? 'You do not have access to this resource (403).',
        statusCode: 403,
      );
    }
    if (status == 404) {
      return AppFailure(
        'API endpoint not found (404). Please update backend or check route.',
        statusCode: 404,
      );
    }
    if (status == 400 || status == 422) {
      return AppFailure(
        serverMsg ?? 'Validation error ($status).',
        statusCode: status,
      );
    }
    if (status != null && status >= 500) {
      return AppFailure(
        serverMsg ?? 'Backend server error ($status). Please try again later.',
        statusCode: status,
      );
    }
    if (error.error is FormatException) {
      return const AppFailure('Unable to parse server response.');
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const AppFailure('The request timed out. Please try again.');
    }
    if (error.type == DioExceptionType.cancel) {
      return const AppFailure('Request cancelled.');
    }
    return const AppFailure(
      'Unable to complete the request. Check your connection and try again.',
    );
  }

  @override
  String toString() => message;
}
