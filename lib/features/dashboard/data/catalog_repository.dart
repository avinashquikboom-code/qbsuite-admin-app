import '../domain/feature_entry.dart';

/// Local navigation metadata, not mock business records.
class CatalogRepository implements DashboardRepository {
  @override
  Future<List<FeatureEntry>> features() async => const [
    FeatureEntry('users-roles', 'Users & Roles'),
    FeatureEntry('employees', 'Employees'),
    FeatureEntry('teams', 'Teams'),
    FeatureEntry('projects', 'Projects'),
    FeatureEntry('tasks', 'Tasks'),
    FeatureEntry('crm-leads', 'CRM & Leads'),
    FeatureEntry('attendance-leaves', 'Attendance & Leaves'),
    FeatureEntry('remote-access', 'Remote Access'),
    FeatureEntry('reports', 'Reports'),
    FeatureEntry('settings', 'Settings'),
  ];
}
