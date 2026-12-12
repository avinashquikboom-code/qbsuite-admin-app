import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:remixicon/remixicon.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../routes/route_names.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../domain/company_analytics.dart';
import '../../domain/feature_entry.dart';
import '../providers/company_analytics_provider.dart';
import '../providers/dashboard_providers.dart';
import '../widgets/animated_charts.dart';
import '../widgets/company_admin_bottom_nav.dart';

class DashboardView extends ConsumerWidget {
  const DashboardView({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _resolveDisplayName(String? apiName, String roleLabel) {
    final trimmed = apiName?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    if (roleLabel == 'SUPER_ADMIN') return 'Super Admin';
    return 'Administrator';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authViewModelProvider).asData?.value;
    final analyticsAsync = ref.watch(companyAnalyticsProvider);
    final featuresAsync = ref.watch(dashboardFeaturesProvider);
    final filter = ref.watch(analyticsFilterProvider);
    final roleLabel = (session?.role ?? 'ADMIN').toUpperCase();
    final unread = analyticsAsync.asData?.value.kpis.unreadNotifications ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FA),
      drawer: _CompanyAdminDrawer(
        email: session?.email ?? 'Admin',
        role: roleLabel,
        displayName: _resolveDisplayName(
          analyticsAsync.asData?.value.userName,
          roleLabel,
        ),
        companyName:
            analyticsAsync.asData?.value.companyName ?? AppConfig.title,
        features: featuresAsync.asData?.value ?? const [],
        onNotificationsTap: () => context.goNamed(RouteNames.notifications),
        onProfileTap: () => context.goNamed(RouteNames.profile),
        onFeatureTap: (item) => context.goNamed(
          RouteNames.feature,
          pathParameters: {'id': item.id},
          extra: item.title,
        ),
        onSignOutTap: () => ref.read(authViewModelProvider.notifier).signOut(),
      ),
      bottomNavigationBar: const CompanyAdminBottomNav(currentIndex: 0),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            ref.invalidate(companyAnalyticsProvider);
            ref.invalidate(dashboardFeaturesProvider);
            await ref.read(companyAnalyticsProvider.future).catchError(
                  (_) => throw Exception('Refresh failed'),
                );
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final kpiCols = width >= 900 ? 4 : (width >= 600 ? 3 : 2);

              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 1. Modern Header
                  SliverToBoxAdapter(
                    child: _DashboardHeader(
                      unreadCount: unread,
                      onNotificationsTap: () =>
                          context.goNamed(RouteNames.notifications),
                    ),
                  ),

                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // 2. Welcome Section
                        _WelcomeCard(
                          greeting: _greeting(),
                          roleLabel: roleLabel,
                          displayName: _resolveDisplayName(
                            analyticsAsync.asData?.value.userName,
                            roleLabel,
                          ),
                          companyName:
                              analyticsAsync.asData?.value.companyName ??
                                  'Company Operations & Analytics',
                          dateText: DateFormat('EEEE, d MMM yyyy')
                              .format(DateTime.now()),
                        ),
                        const SizedBox(height: 18),

                        // 3. Business KPI Cards
                        _SectionHeader(
                          title: 'Business Overview',
                          subtitle: 'Live organizational metrics',
                        ),
                        const SizedBox(height: 10),
                        analyticsAsync.when(
                          loading: () => _KpiSkeletonGrid(columns: kpiCols),
                          error: (err, _) => _AnalyticsErrorBanner(
                            message: err.toString(),
                            onRetry: () =>
                                ref.invalidate(companyAnalyticsProvider),
                          ),
                          data: (data) => _KpiGrid(
                            columns: kpiCols,
                            kpis: data.kpis,
                            onNavigateFeature: (id, title) => context.goNamed(
                              RouteNames.feature,
                              pathParameters: {'id': id},
                              extra: title,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),

                        // 4. Visual Analytics & Animated Graphs
                        _SectionHeader(
                          title: 'Visual Analytics',
                          subtitle: 'Performance trends & breakdown',
                        ),
                        const SizedBox(height: 10),
                        analyticsAsync.when(
                          loading: () => const Column(
                            children: [
                              DashboardSkeletonBox(height: 220),
                              SizedBox(height: 12),
                              DashboardSkeletonBox(height: 210),
                            ],
                          ),
                          error: (err, _) => _AnalyticsErrorBanner(
                            message: 'Unable to load analytics charts.',
                            onRetry: () =>
                                ref.invalidate(companyAnalyticsProvider),
                          ),
                          data: (data) => _AnalyticsSection(
                            data: data,
                            filter: filter,
                            onGrowthRangeChanged: (r) => ref
                                .read(analyticsFilterProvider.notifier)
                                .setGrowthRange(r),
                            onAttendanceRangeChanged: (r) => ref
                                .read(analyticsFilterProvider.notifier)
                                .setAttendanceRange(r),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.unreadCount,
    required this.onNotificationsTap,
  });

  final int unreadCount;
  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Remix.shield_star_line,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'QB Suite Admin',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'Executive Workspace',
                  style: AppTypography.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                tooltip: 'Notifications',
                onPressed: onNotificationsTap,
                icon: const Icon(Remix.notification_3_line, size: 22),
              ),
              if (unreadCount > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Builder(
            builder: (scaffoldContext) => IconButton(
              tooltip: 'Open Menu',
              onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Remix.menu_line, size: 19),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompanyAdminDrawer extends StatelessWidget {
  const _CompanyAdminDrawer({
    required this.email,
    required this.role,
    required this.displayName,
    required this.companyName,
    required this.features,
    required this.onNotificationsTap,
    required this.onProfileTap,
    required this.onFeatureTap,
    required this.onSignOutTap,
  });

  final String email;
  final String role;
  final String displayName;
  final String companyName;
  final List<FeatureEntry> features;
  final VoidCallback onNotificationsTap;
  final VoidCallback onProfileTap;
  final ValueChanged<FeatureEntry> onFeatureTap;
  final VoidCallback onSignOutTap;

  IconData _iconFor(String id) => switch (id) {
        'users-roles' => Remix.shield_user_line,
        'employees' => Remix.team_line,
        'teams' => Remix.group_line,
        'projects' => Remix.folder_chart_line,
        'crm-leads' => Remix.bar_chart_2_line,
        'attendance-leaves' => Remix.calendar_check_line,
        'remote-access' => Remix.home_wifi_line,
        'reports' => Remix.file_chart_line,
        'settings' => Remix.settings_3_line,
        _ => Remix.apps_2_line,
      };

  @override
  Widget build(BuildContext context) {
    final initial =
        displayName.trim().isNotEmpty ? displayName.trim()[0].toUpperCase() : 'A';
    return Drawer(
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Premium Profile Header
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.1),
                    const Color(0xFFF8FAFC),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Stack(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.primary,
                            child: Text(
                              initial,
                              style: AppTypography.inter(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          role,
                          style: AppTypography.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF166534),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.inter(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.inter(
                      fontSize: 12,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Remix.building_2_line,
                        size: 13,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          companyName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                children: [
                  _drawerSectionLabel('MAIN'),
                  _drawerItem(
                    icon: Remix.home_5_line,
                    label: 'Dashboard',
                    selected: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  if (features.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _drawerSectionLabel('MODULES'),
                    ...features.map(
                      (f) => _drawerItem(
                        icon: _iconFor(f.id),
                        label: f.title,
                        onTap: () {
                          Navigator.of(context).pop();
                          onFeatureTap(f);
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  _drawerSectionLabel('ACCOUNT'),
                  _drawerItem(
                    icon: Remix.notification_3_line,
                    label: 'Notifications',
                    onTap: () {
                      Navigator.of(context).pop();
                      onNotificationsTap();
                    },
                  ),
                  _drawerItem(
                    icon: Remix.user_3_line,
                    label: 'My Profile',
                    onTap: () {
                      Navigator.of(context).pop();
                      onProfileTap();
                    },
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onSignOutTap();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    backgroundColor: const Color(0xFFFEF2F2),
                    side: const BorderSide(color: Color(0xFFFECACA)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Remix.logout_box_r_line, size: 17),
                  label: Text(
                    'Sign Out',
                    style: AppTypography.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      child: Text(
        text,
        style: AppTypography.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: const Color(0xFF94A3B8),
        ),
      ),
    );
  }

  Widget _drawerItem({
    required IconData icon,
    required String label,
    bool selected = false,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    icon,
                    size: 16.5,
                    color: selected ? Colors.white : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.inter(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                Icon(
                  Remix.arrow_right_s_line,
                  size: 16,
                  color: selected
                      ? AppColors.primary
                      : const Color(0xFFCBD5E1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({
    required this.greeting,
    required this.roleLabel,
    required this.displayName,
    required this.companyName,
    required this.dateText,
  });

  final String greeting;
  final String roleLabel;
  final String displayName;
  final String companyName;
  final String dateText;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  roleLabel,
                  style: AppTypography.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF166534),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dateText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTypography.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '$greeting, $displayName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.inter(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            companyName,
            style: AppTypography.inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.inter(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: AppTypography.inter(
                  fontSize: 11.5,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({
    required this.columns,
    required this.kpis,
    required this.onNavigateFeature,
  });

  final int columns;
  final CompanyKpis kpis;
  final void Function(String id, String title) onNavigateFeature;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _KpiItem(
        label: 'Total Employees',
        value: kpis.totalEmployees,
        icon: Remix.team_line,
        color: AppColors.primary,
        delta: kpis.employeeGrowthPercent,
        featureId: 'employees',
        featureTitle: 'Employees',
      ),
      _KpiItem(
        label: 'Active Employees',
        value: kpis.activeEmployees,
        icon: Remix.user_follow_line,
        color: const Color(0xFF16A34A),
        featureId: 'employees',
        featureTitle: 'Employees',
      ),
      _KpiItem(
        label: 'Active Teams',
        value: kpis.activeTeams,
        icon: Remix.group_line,
        color: const Color(0xFF2563EB),
        featureId: 'teams',
        featureTitle: 'Teams',
      ),
      _KpiItem(
        label: 'Total Projects',
        value: kpis.totalProjects,
        icon: Remix.folder_3_line,
        color: const Color(0xFF0B1547),
        featureId: 'projects',
        featureTitle: 'Projects',
      ),
      _KpiItem(
        label: 'Active Projects',
        value: kpis.activeProjects,
        icon: Remix.rocket_line,
        color: const Color(0xFF059669),
        featureId: 'projects',
        featureTitle: 'Projects',
      ),
      _KpiItem(
        label: 'CRM Leads',
        value: kpis.totalCrmLeads,
        icon: Remix.bar_chart_2_line,
        color: const Color(0xFF7C3AED),
        delta: kpis.leadsGrowthPercent,
        featureId: 'crm-leads',
        featureTitle: 'CRM & Leads',
      ),
      _KpiItem(
        label: 'Attendance Today',
        value: kpis.attendanceToday,
        icon: Remix.calendar_check_line,
        color: const Color(0xFF0284C7),
        featureId: 'attendance-leaves',
        featureTitle: 'Attendance & Leaves',
      ),
      _KpiItem(
        label: 'Pending Leaves',
        value: kpis.pendingLeaveRequests,
        icon: Remix.time_line,
        color: const Color(0xFFD97706),
        featureId: 'attendance-leaves',
        featureTitle: 'Attendance & Leaves',
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cards.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.55,
      ),
      itemBuilder: (context, index) {
        final c = cards[index];
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onNavigateFeature(c.featureId, c.featureTitle),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: c.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(c.icon, size: 16, color: c.color),
                      ),
                      const Spacer(),
                      if (c.delta != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.delta! >= 0
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${c.delta! >= 0 ? '+' : ''}${c.delta!.toStringAsFixed(1)}%',
                            style: AppTypography.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: c.delta! >= 0
                                  ? const Color(0xFF166534)
                                  : const Color(0xFFB91C1C),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedCounterText(
                        value: c.value,
                        style: AppTypography.inter(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        c.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.featureId,
    required this.featureTitle,
    this.delta,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final String featureId;
  final String featureTitle;
  final double? delta;
}

class _AnalyticsSection extends StatelessWidget {
  const _AnalyticsSection({
    required this.data,
    required this.filter,
    required this.onGrowthRangeChanged,
    required this.onAttendanceRangeChanged,
  });

  final CompanyAnalytics data;
  final AnalyticsFilterState filter;
  final ValueChanged<String> onGrowthRangeChanged;
  final ValueChanged<String> onAttendanceRangeChanged;

  @override
  Widget build(BuildContext context) {
    final currencyFmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );

    return Column(
      children: [
        // A. Employee Growth Line Chart
        _ChartCard(
          title: 'Employee Growth',
          subtitle: 'Cumulative headcount trend',
          trailing: _FilterPills(
            options: const {'6m': '6M', '12m': '12M'},
            selected: filter.growthRange,
            onChanged: onGrowthRangeChanged,
          ),
          child: AnimatedLineChart(
            points: data.employeeGrowth,
            lineColor: AppColors.primary,
          ),
        ),
        const SizedBox(height: 12),

        // B. Attendance Analytics Bar Chart
        _ChartCard(
          title: 'Attendance Analytics',
          subtitle: filter.attendanceRange == 'weekly'
              ? 'Last 7 days breakdown'
              : 'Today\'s breakdown',
          trailing: _FilterPills(
            options: const {'daily': 'Daily', 'weekly': 'Weekly'},
            selected: filter.attendanceRange,
            onChanged: onAttendanceRangeChanged,
          ),
          child: AnimatedBarChart(
            items: [
              BarChartItem(
                label: 'Present',
                value: data.attendanceAnalytics.present,
                color: const Color(0xFF16A34A),
              ),
              BarChartItem(
                label: 'Late',
                value: data.attendanceAnalytics.late,
                color: const Color(0xFFD97706),
              ),
              BarChartItem(
                label: 'Absent',
                value: data.attendanceAnalytics.absent,
                color: const Color(0xFFDC2626),
              ),
              BarChartItem(
                label: 'On Leave',
                value: data.attendanceAnalytics.onLeave,
                color: const Color(0xFF2563EB),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // C. CRM Leads Analytics
        _ChartCard(
          title: 'CRM Leads Trend',
          subtitle: 'Pipeline performance & conversions',
          child: Column(
            children: [
              AnimatedLineChart(
                points: data.leadsAnalytics.trend,
                lineColor: const Color(0xFF7C3AED),
                height: 160,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _MiniStat(
                    label: 'Won',
                    value: data.leadsAnalytics.won,
                    color: const Color(0xFF16A34A),
                  ),
                  _MiniStat(
                    label: 'Converted',
                    value: data.leadsAnalytics.converted,
                    color: const Color(0xFF2563EB),
                  ),
                  _MiniStat(
                    label: 'Pending',
                    value: data.leadsAnalytics.pending,
                    color: const Color(0xFFD97706),
                  ),
                  _MiniStat(
                    label: 'Lost',
                    value: data.leadsAnalytics.lost,
                    color: const Color(0xFFDC2626),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // D. Project Analytics Donut Chart
        _ChartCard(
          title: 'Project Analytics',
          subtitle: 'Status distribution across workspace',
          child: AnimatedDonutChart(
            centerLabel: 'Projects',
            segments: [
              DonutSegment(
                label: 'Active',
                value: data.projectAnalytics.active,
                color: AppColors.primary,
              ),
              DonutSegment(
                label: 'Completed',
                value: data.projectAnalytics.completed,
                color: const Color(0xFF2563EB),
              ),
              DonutSegment(
                label: 'Pending',
                value: data.projectAnalytics.pending,
                color: const Color(0xFFD97706),
              ),
              DonutSegment(
                label: 'Overdue',
                value: data.projectAnalytics.overdue,
                color: const Color(0xFFDC2626),
              ),
            ],
          ),
        ),

        // E. Revenue Analytics (shown only when real invoice data exists)
        if (data.revenueAnalytics.available) ...[
          const SizedBox(height: 12),
          _ChartCard(
            title: 'Revenue Performance',
            subtitle:
                'This month: ${currencyFmt.format(data.revenueAnalytics.currentMonthRevenue)}',
            child: AnimatedLineChart(
              points: data.revenueAnalytics.series,
              lineColor: const Color(0xFF0F766E),
              height: 165,
            ),
          ),
        ],
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.inter(
                        fontSize: 11.5,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _FilterPills extends StatelessWidget {
  const _FilterPills({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.entries.map((e) {
          final active = e.key == selected;
          return GestureDetector(
            onTap: () => onChanged(e.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: active ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                e.value,
                style: AppTypography.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: active ? AppColors.primary : const Color(0xFF64748B),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: AppTypography.inter(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: AppTypography.inter(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiSkeletonGrid extends StatelessWidget {
  const _KpiSkeletonGrid({required this.columns});
  final int columns;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 6,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.55,
      ),
      itemBuilder: (_, _) => const DashboardSkeletonBox(),
    );
  }
}

class _AnalyticsErrorBanner extends StatelessWidget {
  const _AnalyticsErrorBanner({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Remix.error_warning_line,
              color: Color(0xFFDC2626), size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTypography.inter(
                fontSize: 12.5,
                color: const Color(0xFF991B1B),
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
