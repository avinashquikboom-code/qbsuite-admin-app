import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/session.dart';
import '../config/environment.dart';
import '../errors/app_failure.dart';
import '../logging/dev_logger.dart';
import '../storage/session_store.dart';

final dioProvider = Provider<Dio>((ref) {
  final store = ref.watch(sessionStoreProvider);
  final dio = createApiDio(store: store, baseUrl: Environment.apiBaseUrl);
  ref.onDispose(() => dio.close(force: true));
  return dio;
});

/// Plain factory keeps HTTP behavior independently testable.
Dio createApiDio({
  required SessionStore store,
  required String baseUrl,
  HttpClientAdapter? adapter,
}) {
  final options = BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 30),
    headers: {'Accept': 'application/json'},
  );
  final dio = Dio(options);
  final refreshDio = Dio(options);
  if (adapter != null) {
    dio.httpClientAdapter = adapter;
    refreshDio.httpClientAdapter = adapter;
  }

  Completer<Session?>? refreshInFlight;

  Future<Session?> refreshSession(Session currentSession) async {
    final existing = refreshInFlight;
    if (existing != null) {
      return existing.future;
    }

    final completer = Completer<Session?>();
    refreshInFlight = completer;

    () async {
      try {
        final refreshToken = currentSession.refreshToken?.trim();
        if (refreshToken == null || refreshToken.isEmpty) {
          await store.clear();
          completer.complete(null);
          return;
        }

        final response = await refreshDio.post<Object?>(
          '/auth/refresh',
          data: {'refreshToken': refreshToken},
          options: Options(extra: {'public': true, 'skipRefresh': true}),
        );

        final parsed = _extractRefreshedTokens(response.data);
        if (parsed == null) {
          await store.clear();
          completer.complete(null);
          return;
        }

        final updated = Session(
          accessToken: parsed.$1,
          refreshToken: parsed.$2 ?? refreshToken,
          email: currentSession.email,
          role: currentSession.role,
          userId: currentSession.userId,
          employeeId: currentSession.employeeId,
        );
        await store.save(updated);
        completer.complete(updated);
      } on DioException catch (refreshErr) {
        final status = refreshErr.response?.statusCode;
        // Only clear stored session when the backend explicitly rejects the
        // refresh token (401/403). Keep session on network/timeout/5xx errors.
        if (status == 401 || status == 403) {
          try {
            await store.clear();
          } catch (_) {
            /* Memory session is already cleared. */
          }
          completer.complete(null);
          return;
        }
        completer.completeError(
          refreshErr.error is AppFailure
              ? refreshErr.error!
              : AppFailure.fromDio(refreshErr),
        );
      } catch (err) {
        completer.completeError(err);
      } finally {
        if (identical(refreshInFlight, completer)) {
          refreshInFlight = null;
        }
      }
    }();

    return completer.future;
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (reqOptions, handler) {
        try {
          Environment.validate(requireUrl: true, baseUrl: baseUrl);
        } catch (_) {
          handler.reject(
            DioException(
              requestOptions: reqOptions,
              error: const AppFailure(
                'Configure API_BASE_URL before signing in.',
              ),
            ),
          );
          return;
        }
        // API credentials must never be forwarded to another origin.
        if (reqOptions.uri.origin != Uri.parse(baseUrl).origin) {
          handler.reject(
            DioException(
              requestOptions: reqOptions,
              error: const AppFailure(
                'The request must use the configured API host.',
              ),
            ),
          );
          return;
        }
        reqOptions.headers.remove('Authorization');
        reqOptions.headers.remove('authorization');
        reqOptions.extra['_sessionVersion'] = store.version;
        final override = reqOptions.extra['bearer'];
        final token = override is String && override.isNotEmpty
            ? override
            : store.current?.accessToken;
        if (reqOptions.extra['public'] != true && token != null) {
          reqOptions.headers['Authorization'] = 'Bearer $token';
        }
        // Do not log bodies, credentials, user data, or Authorization headers.
        reqOptions.extra['_startedAt'] = DateTime.now().millisecondsSinceEpoch;
        DevLogger.http(reqOptions.method, reqOptions.path, note: 'started');
        handler.next(reqOptions);
      },
      onResponse: (response, handler) {
        final started = response.requestOptions.extra['_startedAt'] as int?;
        final durationMs = started != null
            ? DateTime.now().millisecondsSinceEpoch - started
            : null;
        DevLogger.http(
          response.requestOptions.method,
          response.requestOptions.path,
          statusCode: response.statusCode,
          durationMs: durationMs,
        );
        handler.next(response);
      },
      onError: (error, handler) async {
        final req = error.requestOptions;
        final started = req.extra['_startedAt'] as int?;
        final durationMs = started != null
            ? DateTime.now().millisecondsSinceEpoch - started
            : null;
        DevLogger.warn(
          'HTTP',
          '${req.method} ${req.path} failed (${error.response?.statusCode ?? 'network'}${durationMs != null ? ', ${durationMs}ms' : ''})',
          error: error.message,
        );
        final isUnauthorized = error.response?.statusCode == 401;
        final isPublic = req.extra['public'] == true;
        final skipRefresh =
            req.extra['skipRefresh'] == true || req.path.contains('/auth/refresh');
        final alreadyRetried = req.extra['_retried'] == true;
        final currentSession = store.current;

        if (isUnauthorized &&
            !isPublic &&
            !skipRefresh &&
            !alreadyRetried &&
            currentSession != null) {
          try {
            Session? nextSession;
            // If another concurrent request already rotated the token, reuse it.
            if (req.extra['_sessionVersion'] != store.version) {
              nextSession = store.current;
            } else {
              nextSession = await refreshSession(currentSession);
            }

            if (nextSession != null && nextSession.accessToken.isNotEmpty) {
              final retriedHeaders = Map<String, dynamic>.from(req.headers)
                ..['Authorization'] = 'Bearer ${nextSession.accessToken}';
              final retriedExtra = Map<String, dynamic>.from(req.extra)
                ..['_retried'] = true
                ..['_sessionVersion'] = store.version;

              final retriedResponse = await dio.fetch<Object?>(
                req.copyWith(headers: retriedHeaders, extra: retriedExtra),
              );
              handler.resolve(retriedResponse);
              return;
            }
          } on AppFailure catch (transientFailure) {
            handler.next(error.copyWith(error: transientFailure));
            return;
          } on DioException catch (retryError) {
            handler.next(
              retryError.copyWith(
                error: retryError.error is AppFailure
                    ? retryError.error
                    : AppFailure.fromDio(retryError),
              ),
            );
            return;
          } catch (_) {
            // Fall through to standard AppFailure error handling.
          }
        }

        handler.next(
          error.copyWith(
            error: error.error is AppFailure
                ? error.error
                : AppFailure.fromDio(error),
          ),
        );
      },
    ),
  );
  return dio;
}

(String, String?)? _extractRefreshedTokens(Object? body) {
  if (body is! Map) return null;
  final payload = body['data'] is Map ? body['data'] as Map : body;
  final tokens = payload['tokens'] is Map ? payload['tokens'] as Map : payload;
  final accessToken = tokens['accessToken'];
  final refreshToken = tokens['refreshToken'];
  if (accessToken is! String || accessToken.trim().isEmpty) {
    return null;
  }
  return (
    accessToken.trim(),
    refreshToken is String && refreshToken.trim().isNotEmpty
        ? refreshToken.trim()
        : null,
  );
}
