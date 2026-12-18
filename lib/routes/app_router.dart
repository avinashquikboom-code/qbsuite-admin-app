import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/app_widgets.dart';
import '../core/employee_push_notifications.dart';
import '../features/admin_modules/presentation/views/admin_module_screens.dart';
import '../features/admin_modules/presentation/views/company_reports_view.dart';
import '../features/admin_modules/presentation/views/tasks_module_view.dart';
import '../features/auth/presentation/viewmodels/auth_viewmodel.dart';
import '../features/auth/presentation/views/login_view.dart';
import '../features/auth/presentation/views/splash_view.dart';
import '../features/dashboard/presentation/providers/dashboard_providers.dart';
import '../features/dashboard/presentation/views/dashboard_view.dart';
import '../features/dashboard/presentation/widgets/company_admin_bottom_nav.dart';
import '../features/notifications/presentation/views/notifications_view.dart';
import '../features/profile/presentation/views/profile_view.dart';
import 'route_names.dart';

// Keep the router stable across authentication transitions.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authViewModelProvider, (_, next) => refresh.value++);
  final router = GoRouter(
    navigatorKey: EmployeePushNotifications.navigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, route) {
      final auth = ref.read(authViewModelProvider);
      final atLogin = route.matchedLocation == '/login';
      final atSplash = route.matchedLocation == '/splash';
      if (auth.isLoading) return null; // Gate below blocks protected content.
      final signedIn = auth.asData?.value != null;
      if (signedIn && atSplash) return '/';
      if (!signedIn && !atLogin && !atSplash) {
        return Uri(
          path: '/login',
          queryParameters: {'from': route.uri.toString()},
        ).toString();
      }
      if (signedIn && atLogin) {
        final from = route.uri.queryParameters['from'];
        final uri = from == null ? null : Uri.tryParse(from);
        return uri != null &&
                !uri.hasAuthority &&
                !uri.hasScheme &&
                from!.startsWith('/') &&
                uri.path != '/login'
            ? from
            : '/';
      }
      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      appBar: AppAppBar(title: 'Page not found', onBack: () => context.go('/')),
      body: const AppEmptyState(title: 'Page not found'),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, state) => const SplashView()),
      GoRoute(
        path: '/login',
        name: RouteNames.login,
        builder: (_, state) => const LoginView(),
      ),
      ShellRoute(
        builder: (_, state, child) => _SessionGate(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: RouteNames.dashboard,
            builder: (_, state) => const DashboardView(),
            routes: [
              GoRoute(
                path: 'features/:id',
                name: RouteNames.feature,
                builder: (_, state) => _FeatureView(
                  id: state.pathParameters['id']!,
                  showBottomNav: state.uri.queryParameters['nav'] == 'bottom',
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/profile',
            name: RouteNames.profile,
            builder: (_, state) => const ProfileView(),
          ),
          GoRoute(
            path: '/notifications',
            name: RouteNames.notifications,
            builder: (_, state) => const NotificationsView(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _SessionGate extends ConsumerWidget {
  const _SessionGate({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authViewModelProvider);
    if (auth.isLoading) return const AppSplashScreen();
    if (auth.asData?.value == null) return const Scaffold(body: AppLoader());
    return child;
  }
}

class _FeatureView extends ConsumerWidget {
  const _FeatureView({required this.id, this.showBottomNav = false});
  final String id;
  final bool showBottomNav;

  String get _title => switch (id) {
        'employees' => 'Employees',
        'projects' => 'Projects',
        'tasks' => 'Tasks',
        'crm-leads' => 'CRM & Leads',
        'reports' => 'Reports',
        'teams' => 'Teams',
        'attendance-leaves' => 'Attendance & Leaves',
        'remote-access' => 'Remote Access',
        'users-roles' => 'Users & Roles',
        'settings' => 'Settings',
        _ => 'Module',
      };

  Widget? _moduleBody() => switch (id) {
        'employees' => const EmployeesModuleView(),
        'projects' => const ProjectsModuleView(),
        'tasks' => const TasksModuleView(),
        'crm-leads' => const CrmLeadsModuleView(),
        'reports' => const CompanyReportsView(),
        'users-roles' => const UsersRolesModuleView(),
        'teams' => const TeamsModuleView(),
        'attendance-leaves' => const AttendanceLeavesModuleView(),
        'remote-access' => const RemoteAccessModuleView(),
        _ => null,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customBody = _moduleBody();
    return Scaffold(
      appBar: AppAppBar(
        title: _title,
        onBack: () => context.goNamed(RouteNames.dashboard),
      ),
      bottomNavigationBar: showBottomNav
          ? CompanyAdminBottomNav(
              currentIndex: CompanyAdminBottomNav.indexForFeatureId(id),
            )
          : null,
      body: SafeArea(
        child: customBody ??
            ref.watch(dashboardFeaturesProvider).when(
                  loading: () => const AppLoader(),
                  error: (e, s) => AppErrorWidget(message: e.toString()),
                  data: (items) {
                    final matches = items.where((item) => item.id == id);
                    return AppEmptyState(
                      title: matches.isEmpty
                          ? 'Feature not found'
                          : matches.first.title,
                      message: matches.isEmpty
                          ? null
                          : 'This feature is not connected yet.',
                    );
                  },
                ),
      ),
    );
  }
}
