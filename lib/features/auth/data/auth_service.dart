import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/logging/dev_logger.dart';
import '../domain/session.dart';

const adminAccessRestrictedMessage =
    'Access Restricted. This application is available only to authorized Admin accounts.';

class AuthService {
  AuthService(this._dio);
  final Dio _dio;
  Future<Session> signIn(String email, String password) async {
    final normalized = loginIdentifier(email);
    DevLogger.info(
      'ADMIN_AUTH',
      'signIn start baseUrl=${_dio.options.baseUrl} endpoint=${AppConfig.loginEndpoint} identifier=${_maskIdentifier(normalized)} passwordLen=${password.length}',
    );
    try {
      final response = await _dio.post<Object?>(
        AppConfig.loginEndpoint,
        data: {'email': normalized, 'password': password},
        options: Options(
          extra: {'public': true},
          headers: {'x-client-type': 'admin'},
        ),
      );
      DevLogger.info(
        'ADMIN_AUTH',
        'signIn response status=${response.statusCode} path=${response.requestOptions.path}',
      );
      final body = response.data;
      if (body is! Map) throw const AppFailure('Invalid sign-in response.');
      final payload = body['data'] is Map ? body['data'] as Map : body;
      final tokens = payload['tokens'];
      final user = payload['user'];
      final token = tokens is Map
          ? tokens['accessToken']
          : payload['accessToken'];
      final refreshToken = tokens is Map ? tokens['refreshToken'] : null;
      if (user is! Map || token is! String || token.trim().isEmpty) {
        throw const AppFailure('Invalid sign-in response.');
      }
      final role = user['role']?.toString().trim().toUpperCase() ?? '';
      DevLogger.info(
        'ADMIN_AUTH',
        'signIn parsed userId=${user['id']} role=$role allowed=${AppConfig.allowedRoles.contains(role)}',
      );
      if (!AppConfig.allowedRoles.contains(role)) {
        DevLogger.warn('ADMIN_AUTH', 'role rejected role=$role');
        throw const AppFailure(adminAccessRestrictedMessage);
      }
      return Session(
        accessToken: token,
        email: user['email']?.toString() ?? email.trim(),
        role: role,
        refreshToken: refreshToken is String ? refreshToken : null,
        userId: user['id']?.toString(),
        employeeId:
            user['employeeId']?.toString() ??
            (user['employee'] is Map
                ? (user['employee'] as Map)['employeeCode']?.toString()
                : null),
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final message = _serverMessage(error);
      final body = error.response?.data;
      final code = body is Map ? body['code']?.toString() : null;
      DevLogger.warn(
        'ADMIN_AUTH',
        'signIn DioException status=$status code=$code message=$message path=${error.requestOptions.path}',
        error: error.message,
      );
      if (status == 400 || status == 422) {
        throw AppFailure(message ?? 'Please enter a valid email and password.');
      }
      if (status == 401) {
        throw AppFailure(message ?? 'Invalid credentials');
      }
      if (status == 403) {
        throw AppFailure(message ?? adminAccessRestrictedMessage);
      }
      if (status != null && status >= 500) {
        throw const AppFailure(
          'Server error. Please try again later.',
        );
      }
      if (message != null) throw AppFailure(message);
      throw error.error is AppFailure
          ? error.error!
          : AppFailure.fromDio(error);
    }
  }
}

String _maskIdentifier(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '***';
  final at = trimmed.indexOf('@');
  if (at > 0) {
    final prefix = trimmed.substring(0, at < 2 ? at : 2);
    return '$prefix***${trimmed.substring(at)}';
  }
  if (trimmed.length <= 4) return '***';
  return '${trimmed.substring(0, 2)}***${trimmed.substring(trimmed.length - 2)}';
}

/// The employee login API accepts an email, employee code, or mobile number
/// in the same `email` field.
String loginIdentifier(String raw) {
  final value = raw.trim();
  if (value.contains('@')) return value.toLowerCase();
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (!RegExp(r'[A-Za-z]').hasMatch(value) && digits.length >= 10) {
    return digits.substring(digits.length - 10);
  }
  return value.replaceAll(RegExp(r'\s+'), '');
}

String? _serverMessage(DioException error) {
  final data = error.response?.data;
  if (data is! Map) return null;
  final message = data['message'];
  final text = message is List ? message.join('\n') : message?.toString();
  if (text == null || text.trim().isEmpty) return null;
  return text.trim();
}
