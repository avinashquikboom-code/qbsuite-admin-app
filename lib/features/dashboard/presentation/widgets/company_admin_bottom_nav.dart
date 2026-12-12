import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../routes/route_names.dart';

class CompanyAdminBottomNav extends StatelessWidget {
  const CompanyAdminBottomNav({super.key, required this.currentIndex});

  final int currentIndex;

  static int indexForFeatureId(String? id) => switch (id) {
        'employees' => 1,
        'projects' => 2,
        'crm-leads' => 3,
        'reports' => 4,
        _ => 0,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primary.withValues(alpha: 0.14),
        selectedIndex: currentIndex,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              context.goNamed(RouteNames.dashboard);
              break;
            case 1:
              context.goNamed(
                RouteNames.feature,
                pathParameters: {'id': 'employees'},
                queryParameters: const {'nav': 'bottom'},
                extra: 'Employees',
              );
              break;
            case 2:
              context.goNamed(
                RouteNames.feature,
                pathParameters: {'id': 'projects'},
                queryParameters: const {'nav': 'bottom'},
                extra: 'Projects',
              );
              break;
            case 3:
              context.goNamed(
                RouteNames.feature,
                pathParameters: {'id': 'crm-leads'},
                queryParameters: const {'nav': 'bottom'},
                extra: 'CRM & Leads',
              );
              break;
            case 4:
              context.goNamed(
                RouteNames.feature,
                pathParameters: {'id': 'reports'},
                queryParameters: const {'nav': 'bottom'},
                extra: 'Reports',
              );
              break;
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Remix.home_5_line, size: 20),
            selectedIcon:
                Icon(Remix.home_5_fill, size: 20, color: AppColors.primary),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Remix.team_line, size: 20),
            selectedIcon:
                Icon(Remix.team_fill, size: 20, color: AppColors.primary),
            label: 'Employees',
          ),
          NavigationDestination(
            icon: Icon(Remix.folder_chart_line, size: 20),
            selectedIcon: Icon(Remix.folder_chart_fill,
                size: 20, color: AppColors.primary),
            label: 'Projects',
          ),
          NavigationDestination(
            icon: Icon(Remix.bar_chart_2_line, size: 20),
            selectedIcon: Icon(Remix.bar_chart_2_fill,
                size: 20, color: AppColors.primary),
            label: 'CRM',
          ),
          NavigationDestination(
            icon: Icon(Remix.file_chart_line, size: 20),
            selectedIcon: Icon(Remix.file_chart_fill,
                size: 20, color: AppColors.primary),
            label: 'Reports',
          ),
        ],
      ),
    );
  }
}
