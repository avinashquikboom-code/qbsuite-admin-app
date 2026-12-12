import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/employee_push_notifications.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/logging/dev_logger.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/session_store.dart';
import '../../domain/session.dart';
import '../providers/auth_providers.dart';

final authViewModelProvider = AsyncNotifierProvider<AuthViewModel, Session?>(
  AuthViewModel.new,
);

class AuthViewModel extends AsyncNotifier<Session?> {
  bool _busy = false;
  @override
  Future<Session?> build() async {
    final store = ref.watch(sessionStoreProvider);
    final subscription = store.changes.listen((session) {
      if (ref.mounted) state = AsyncData(session);
    });
    ref.onDispose(subscription.cancel);
    final session = await ref.watch(authRepositoryProvider).restore();
    DevLogger.info(
      'ADMIN_AUTH_VM',
      'restore sessionPresent=${session != null} role=${session?.role ?? 'none'}',
    );
    if (session != null) {
      unawaited(
        EmployeePushNotifications.instance.register(ref.read(dioProvider)),
      );
    }
    return session;
  }

  Future<void> signIn(String email, String password) async {
    if (_busy) return;
    final identifier = email.trim();
    if (!_acceptsLoginIdentifier(identifier) || password.isEmpty) {
      state = AsyncError(
        const AppFailure(
          'Enter your employee ID, email, or mobile and password.',
        ),
        StackTrace.current,
      );
      return;
    }
    _busy = true;
    state = const AsyncLoading();
    DevLogger.info('ADMIN_AUTH_VM', 'signIn dispatched');
    final result = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).signIn(email, password),
    );
    final session = result.asData?.value;
    if (result.hasError) {
      DevLogger.warn('ADMIN_AUTH_VM', 'signIn failed', error: result.error);
    } else {
      DevLogger.info('ADMIN_AUTH_VM', 'signIn succeeded role=${session?.role}');
    }
    if (session != null) {
      await EmployeePushNotifications.instance.register(ref.read(dioProvider));
    }
    if (ref.mounted) state = result;
    _busy = false;
  }

  bool _acceptsLoginIdentifier(String value) {
    if (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) return true;
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'[A-Za-z]').hasMatch(value) &&
        digits.length >= 10 &&
        digits.length <= 15) {
      return true;
    }
    final code = value.replaceAll(RegExp(r'\s+'), '');
    return RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{1,}$').hasMatch(code);
  }

  Future<void> signOut() async {
    if (_busy) return;
    _busy = true;
    state = const AsyncLoading();
    final result = await AsyncValue.guard<Session?>(() async {
      await EmployeePushNotifications.instance.unregister(
        ref.read(dioProvider),
      );
      await ref.read(authRepositoryProvider).signOut();
      return null;
    });
    if (ref.mounted) state = result;
    _busy = false;
  }
}
