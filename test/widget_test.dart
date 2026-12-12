import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qb_company_admin/app/app.dart';
import 'package:qb_company_admin/core/config/app_config.dart';
import 'package:qb_company_admin/core/errors/app_failure.dart';
import 'package:qb_company_admin/core/network/dio_client.dart';
import 'package:qb_company_admin/core/storage/session_store.dart';
import 'package:qb_company_admin/core/utils/paginated_viewmodel.dart';
import 'package:qb_company_admin/features/auth/data/auth_service.dart';
import 'package:qb_company_admin/features/auth/domain/auth_repository.dart';
import 'package:qb_company_admin/features/auth/domain/session.dart';
import 'package:qb_company_admin/features/auth/presentation/providers/auth_providers.dart';
import 'package:qb_company_admin/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:qb_company_admin/routes/app_router.dart';

class FakeAuthRepository implements AuthRepository {
  Session? session;
  int calls = 0;
  Completer<Session>? pending;
  @override
  Future<Session?> restore() async => session;
  @override
  Future<Session> signIn(String email, String password) async {
    calls++;
    final result =
        await (pending?.future ??
            Future.value(
              Session(
                accessToken: 'test-token',
                email: email,
                role: AppConfig.allowedRoles.first,
              ),
            ));
    session = result;
    return result;
  }

  @override
  Future<void> signOut() async {
    session = null;
  }
}

class StubAdapter implements HttpClientAdapter {
  StubAdapter(this.body, {this.status = 200});
  final int status;
  final Object body;
  RequestOptions? request;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class TestPages extends PaginatedViewModel<int> {
  int calls = 0;
  Completer<PageResult<int>>? pending;
  @override
  Future<PageResult<int>> fetchPage(
    String? cursor,
    CancelToken cancelToken,
  ) async {
    calls++;
    if (cursor == null) return PageResult(items: [1], nextCursor: 'next');
    return pending!.future;
  }
}

final pagesProvider =
    AsyncNotifierProvider.autoDispose<TestPages, PagedState<int>>(
      TestPages.new,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('session is persisted securely and cleared on logout', () async {
    final store = SessionStore(const FlutterSecureStorage());
    addTearDown(store.dispose);
    final session = Session(
      accessToken: 'test-token',
      refreshToken: 'refresh-token',
      email: 'sales@example.com',
      role: AppConfig.allowedRoles.first,
      userId: 'user-1',
      employeeId: 'EMP-009',
    );
    await store.save(session);
    final second = SessionStore(const FlutterSecureStorage());
    addTearDown(second.dispose);
    expect((await second.restore())?.email, session.email);
    expect((await second.restore())?.refreshToken, session.refreshToken);
    expect((await second.restore())?.employeeId, session.employeeId);
    await second.clear();
    expect(await store.restore(), isNull);
  });

  test('employee data session version changes on switch and logout', () async {
    final store = SessionStore(const FlutterSecureStorage());
    addTearDown(store.dispose);
    final container = ProviderContainer(
      overrides: [sessionStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    container.listen(authenticatedSessionVersionProvider, (_, _) {});
    expect(container.read(authenticatedSessionVersionProvider), 0);

    await store.save(
      const Session(
        accessToken: 'employee-a-token',
        refreshToken: 'employee-a-refresh',
        email: 'a@example.com',
        role: 'EMPLOYEE',
        userId: '1',
        employeeId: 'EMP-009',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(authenticatedSessionVersionProvider), 1);

    await store.save(
      const Session(
        accessToken: 'employee-b-token',
        refreshToken: 'employee-b-refresh',
        email: 'b@example.com',
        role: 'EMPLOYEE',
        userId: '2',
        employeeId: 'EMP-010',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(authenticatedSessionVersionProvider), 2);

    await store.clear();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(authenticatedSessionVersionProvider), 3);
    expect(store.current, isNull);
  });

  test(
    'HTTP credentials stay on the API origin and 401 clears the session',
    () async {
      final store = SessionStore(const FlutterSecureStorage());
      addTearDown(store.dispose);
      await store.save(
        Session(
          accessToken: 'test-token',
          email: 'test@example.com',
          role: AppConfig.allowedRoles.first,
        ),
      );
      final dio = createApiDio(
        store: store,
        baseUrl: 'https://api.example/api/v1',
      );
      addTearDown(() => dio.close(force: true));
      final adapter = StubAdapter({'ok': true});
      dio.httpClientAdapter = adapter;
      await dio.get<Object?>('/profile');
      expect(adapter.request?.headers['Authorization'], 'Bearer test-token');
      await dio.post<Object?>(
        '/login',
        options: Options(extra: {'public': true}),
      );
      expect(adapter.request?.headers['Authorization'], isNull);
      await expectLater(
        dio.get<Object?>('https://other.example/profile'),
        throwsA(isA<DioException>()),
      );
      expect(store.current, isNotNull);
      dio.httpClientAdapter = StubAdapter({}, status: 401);
      await expectLater(
        dio.get<Object?>('/profile'),
        throwsA(isA<DioException>()),
      );
      expect(store.current, isNull);
      expect(await store.restore(), isNull);
    },
  );

  test('login validates and deduplicates concurrent submissions', () async {
    final repo = FakeAuthRepository();
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await container.read(authViewModelProvider.future);
    final model = container.read(authViewModelProvider.notifier);
    await model.signIn('invalid', '');
    expect(container.read(authViewModelProvider).hasError, isTrue);
    expect(repo.calls, 0);
    repo.pending = Completer<Session>();
    final first = model.signIn('sales@example.com', 'password');
    await model.signIn('sales@example.com', 'password');
    expect(repo.calls, 1);
    repo.pending!.complete(
      Session(
        accessToken: 'token',
        email: 'sales@example.com',
        role: AppConfig.allowedRoles.first,
      ),
    );
    await first;
    expect(
      container.read(authViewModelProvider).requireValue?.email,
      'sales@example.com',
    );
    await model.signOut();
    expect(container.read(authViewModelProvider).requireValue, isNull);
  });

  test(
    'auth service uses existing endpoint and parses wrapped tokens',
    () async {
      final adapter = StubAdapter({
        'data': {
          'tokens': {'accessToken': 'token', 'refreshToken': 'refresh'},
          'user': {
            'id': 42,
            'employeeId': 'EMP-042',
            'email': 'test@example.com',
            'role': AppConfig.allowedRoles.first,
            'employee': {
              'department': 'Production',
              'designation': 'Photographer',
            },
          },
        },
      });
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(() => dio.close(force: true));
      final result = await AuthService(dio)
          .signIn(' test@example.com ', 'secret');
      expect(adapter.request?.path, AppConfig.loginEndpoint);
      expect(adapter.request?.data, {
        'email': 'test@example.com',
        'password': 'secret',
      });
      expect(result.accessToken, 'token');
      expect(result.refreshToken, 'refresh');
      expect(result.userId, '42');
      expect(result.employeeId, 'EMP-042');
      expect(loginIdentifier(' EMP - 011 '), 'EMP-011');
      expect(loginIdentifier('Employee@Company.com'), 'employee@company.com');
      expect(loginIdentifier('+91 98765 43210'), '9876543210');
    },
  );

  test('only authorized Admin roles can sign in', () async {
    final dio = Dio()
      ..httpClientAdapter = StubAdapter({
        'accessToken': 'token',
        'user': {
          'role': 'EMPLOYEE',
          'crmCategory': 'BPO',
          'employee': {'department': 'BPO', 'designation': 'Telecaller'},
        },
      });
    addTearDown(() => dio.close(force: true));
    await expectLater(
      AuthService(dio).signIn('bpo@example.com', 'secret'),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.message,
          'message',
          adminAccessRestrictedMessage,
        ),
      ),
    );
  });

  test('auth service allows SUPER_ADMIN login via /auth/admin/login', () async {
    final adapter = StubAdapter({
      'success': true,
      'tokens': {'accessToken': 'super-token', 'refreshToken': 'super-refresh'},
      'user': {
        'id': 1,
        'email': 'admin@quickboom.com',
        'role': 'SUPER_ADMIN',
      },
    });
    final dio = Dio()..httpClientAdapter = adapter;
    addTearDown(() => dio.close(force: true));
    final result = await AuthService(dio).signIn('admin@quickboom.com', 'secret');
    expect(adapter.request?.path, '/auth/admin/login');
    expect(result.accessToken, 'super-token');
    expect(result.refreshToken, 'super-refresh');
    expect(result.role, 'SUPER_ADMIN');
  });

  test('auth service maps 400, 401, 403, and 500 errors distinctly', () async {
    for (final entry in <int, String>{
      400: 'Email must be an email',
      401: 'Invalid credentials',
      403: 'Account is deactivated.',
      500: 'Server error. Please try again later.',
    }.entries) {
      final dio = Dio()
        ..httpClientAdapter = StubAdapter(
          {'message': entry.value},
          status: entry.key,
        );
      await expectLater(
        AuthService(dio).signIn('admin@quickboom.com', 'secret'),
        throwsA(
          isA<AppFailure>().having((e) => e.message, 'message', entry.value),
        ),
      );
      dio.close(force: true);
    }
  });

  test('auth service rejects invalid tokens and unauthorized roles', () async {
    final dio = Dio()
      ..httpClientAdapter = StubAdapter({
        'accessToken': 'token',
        'user': {'role': 'CUSTOMER'},
      });
    addTearDown(() => dio.close(force: true));
    await expectLater(
      AuthService(dio).signIn('a@b.com', 'secret'),
      throwsA(isA<Exception>()),
    );
    dio.httpClientAdapter = StubAdapter({
      'user': {'role': AppConfig.allowedRoles.first},
    });
    await expectLater(
      AuthService(dio).signIn('a@b.com', 'secret'),
      throwsA(isA<Exception>()),
    );
  });

  test(
    'pagination deduplicates load more and retains items on failure',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final subscription = container.listen(pagesProvider, (_, next) {});
      addTearDown(subscription.close);
      await container.read(pagesProvider.future);
      final model = container.read(pagesProvider.notifier);
      model.pending = Completer<PageResult<int>>();
      final first = model.loadMore();
      await model.loadMore();
      expect(model.calls, 2);
      model.pending!.completeError(Exception('offline'));
      await first;
      expect(container.read(pagesProvider).requireValue.items, [1]);
      expect(container.read(pagesProvider).requireValue.moreError, isNotNull);
      model.pending = Completer<PageResult<int>>();
      final retry = model.loadMore();
      model.pending!.complete(PageResult(items: [2]));
      await retry;
      expect(container.read(pagesProvider).requireValue.items, [1, 2]);
      await model.loadMore();
      expect(model.calls, 3);
    },
  );

  testWidgets('protected deep link survives sign in and logout blocks access', (
    tester,
  ) async {
    final repo = FakeAuthRepository();
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    final target = '/features/work-orders';
    router.go(target);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Choose your login type to continue'), findsOneWidget);
    expect(
      router.routeInformationProvider.value.uri.queryParameters['from'],
      target,
    );
    await container
        .read(authViewModelProvider.notifier)
        .signIn('test@example.com', 'secret');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, target);
    expect(find.text('This feature is not connected yet.'), findsOneWidget);
    await container.read(authViewModelProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(find.text('Choose your login type to continue'), findsOneWidget);
    expect(find.text('This feature is not connected yet.'), findsNothing);
  });

  testWidgets('dashboard adapts to small phones, tablets and large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = FakeAuthRepository()
      ..session = Session(
        accessToken: 'token',
        email: 'test@example.com',
        role: AppConfig.allowedRoles.first,
      );
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    for (final size in [const Size(320, 568), const Size(1024, 768)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppConfig.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
