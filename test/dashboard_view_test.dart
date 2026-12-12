import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qb_company_admin/app/app.dart';
import 'package:qb_company_admin/features/auth/domain/auth_repository.dart';
import 'package:qb_company_admin/features/auth/domain/session.dart';
import 'package:qb_company_admin/features/auth/presentation/providers/auth_providers.dart';
import 'package:qb_company_admin/features/dashboard/data/company_analytics_repository.dart';
import 'package:qb_company_admin/features/dashboard/domain/company_analytics.dart';
import 'package:qb_company_admin/features/dashboard/presentation/providers/company_analytics_provider.dart';

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo(this._session);
  Session? _session;
  @override
  Future<Session?> restore() async => _session;
  @override
  Future<Session> signIn(String email, String password) async => _session!;
  @override
  Future<void> signOut() async {
    _session = null;
  }
}

class _FakeAnalyticsRepo extends CompanyAnalyticsRepository {
  _FakeAnalyticsRepo() : super(Dio());
  final List<(String, String)> calls = [];

  @override
  Future<CompanyAnalytics> fetchAnalytics({
    String range = '6m',
    String attendanceRange = 'daily',
  }) async {
    calls.add((range, attendanceRange));
    return CompanyAnalytics(
      companyName: 'QUIK BOOM MARKETING AGENCY',
      userName: 'Super Admin',
      kpis: const CompanyKpis(
        totalUsers: 18,
        totalEmployees: 24,
        activeEmployees: 22,
        activeTeams: 4,
        totalProjects: 12,
        activeProjects: 7,
        totalCrmLeads: 140,
        attendanceToday: 19,
        pendingLeaveRequests: 2,
        unreadNotifications: 3,
        employeeGrowthPercent: 12.5,
        leadsGrowthPercent: 8.0,
      ),
      employeeGrowth: const [
        ChartPoint(label: 'Jul', value: 14),
        ChartPoint(label: 'Aug', value: 16),
        ChartPoint(label: 'Sep', value: 18),
        ChartPoint(label: 'Oct', value: 20),
        ChartPoint(label: 'Nov', value: 22),
        ChartPoint(label: 'Dec', value: 24),
      ],
      attendanceAnalytics: AttendanceAnalytics(
        range: attendanceRange,
        present: attendanceRange == 'weekly' ? 95 : 19,
        absent: 1,
        late: 2,
        onLeave: 2,
      ),
      leadsAnalytics: const LeadsAnalytics(
        total: 140,
        won: 32,
        lost: 18,
        pending: 60,
        converted: 30,
        trend: [
          ChartPoint(label: 'Jul', value: 15),
          ChartPoint(label: 'Aug', value: 22),
          ChartPoint(label: 'Sep', value: 28),
          ChartPoint(label: 'Oct', value: 25),
          ChartPoint(label: 'Nov', value: 24),
          ChartPoint(label: 'Dec', value: 26),
        ],
      ),
      projectAnalytics: const ProjectAnalytics(
        total: 12,
        active: 7,
        completed: 3,
        pending: 1,
        overdue: 1,
      ),
      revenueAnalytics: const RevenueAnalytics(
        available: false,
        currency: 'INR',
        currentMonthRevenue: 0,
        previousMonthRevenue: 0,
        series: [],
      ),
    );
  }
}

void main() {
  testWidgets(
    'redesigned dashboard renders KPIs, charts, bottom nav, right drawer icon opening left drawer',
    (tester) async {
      final authRepo = _FakeAuthRepo(
        Session(
          accessToken: 'token',
          email: 'admin@quikboom.com',
          role: 'SUPER_ADMIN',
        ),
      );
      final analyticsRepo = _FakeAnalyticsRepo();

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          companyAnalyticsRepositoryProvider.overrideWithValue(analyticsRepo),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await tester.pumpAndSettle();

      expect(find.text('QB Suite Admin'), findsOneWidget);
      expect(find.text('SUPER_ADMIN'), findsOneWidget);
      expect(find.text('Business Overview'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byTooltip('Open Menu'), findsOneWidget);
      expect(find.byTooltip('Account Menu'), findsNothing);

      // Open left-side Drawer via right-side drawer button
      await tester.tap(find.byTooltip('Open Menu'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);

      // Close drawer
      Navigator.of(tester.element(find.byType(Drawer))).pop();
      await tester.pumpAndSettle();

      // Scroll to Visual Analytics & switch filter to 12M
      await tester.scrollUntilVisible(
        find.text('Visual Analytics'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Visual Analytics'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('12M'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('12M'));
      await tester.pumpAndSettle();
      expect(analyticsRepo.calls.any((c) => c.$1 == '12m'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
