class ChartPoint {
  const ChartPoint({required this.label, required this.value});
  final String label;
  final double value;
}

class CompanyKpis {
  const CompanyKpis({
    required this.totalUsers,
    required this.totalEmployees,
    required this.activeEmployees,
    required this.activeTeams,
    required this.totalProjects,
    required this.activeProjects,
    required this.totalCrmLeads,
    required this.attendanceToday,
    required this.pendingLeaveRequests,
    required this.unreadNotifications,
    this.employeeGrowthPercent,
    this.leadsGrowthPercent,
  });

  final int totalUsers;
  final int totalEmployees;
  final int activeEmployees;
  final int activeTeams;
  final int totalProjects;
  final int activeProjects;
  final int totalCrmLeads;
  final int attendanceToday;
  final int pendingLeaveRequests;
  final int unreadNotifications;
  final double? employeeGrowthPercent;
  final double? leadsGrowthPercent;

  factory CompanyKpis.fromJson(Map<String, dynamic> json) => CompanyKpis(
        totalUsers: _toInt(json['totalUsers']),
        totalEmployees: _toInt(json['totalEmployees']),
        activeEmployees: _toInt(json['activeEmployees']),
        activeTeams: _toInt(json['activeTeams']),
        totalProjects: _toInt(json['totalProjects']),
        activeProjects: _toInt(json['activeProjects']),
        totalCrmLeads: _toInt(json['totalCrmLeads']),
        attendanceToday: _toInt(json['attendanceToday']),
        pendingLeaveRequests: _toInt(json['pendingLeaveRequests']),
        unreadNotifications: _toInt(json['unreadNotifications']),
        employeeGrowthPercent: _toDoubleOrNull(json['employeeGrowthPercent']),
        leadsGrowthPercent: _toDoubleOrNull(json['leadsGrowthPercent']),
      );
}

class AttendanceAnalytics {
  const AttendanceAnalytics({
    required this.range,
    required this.present,
    required this.absent,
    required this.late,
    required this.onLeave,
  });

  final String range;
  final int present;
  final int absent;
  final int late;
  final int onLeave;

  int get total => present + absent + late + onLeave;

  factory AttendanceAnalytics.fromJson(Map<String, dynamic> json) =>
      AttendanceAnalytics(
        range: (json['range'] ?? 'daily').toString(),
        present: _toInt(json['present']),
        absent: _toInt(json['absent']),
        late: _toInt(json['late']),
        onLeave: _toInt(json['onLeave']),
      );
}

class LeadsAnalytics {
  const LeadsAnalytics({
    required this.total,
    required this.won,
    required this.lost,
    required this.pending,
    required this.converted,
    required this.trend,
  });

  final int total;
  final int won;
  final int lost;
  final int pending;
  final int converted;
  final List<ChartPoint> trend;

  factory LeadsAnalytics.fromJson(Map<String, dynamic> json) {
    final rawTrend = (json['trend'] as List?) ?? const [];
    return LeadsAnalytics(
      total: _toInt(json['total']),
      won: _toInt(json['won']),
      lost: _toInt(json['lost']),
      pending: _toInt(json['pending']),
      converted: _toInt(json['converted']),
      trend: rawTrend
          .whereType<Map>()
          .map(
            (e) => ChartPoint(
              label: (e['label'] ?? '').toString(),
              value: _toDouble(e['count']),
            ),
          )
          .toList(),
    );
  }
}

class ProjectAnalytics {
  const ProjectAnalytics({
    required this.total,
    required this.active,
    required this.completed,
    required this.pending,
    required this.overdue,
  });

  final int total;
  final int active;
  final int completed;
  final int pending;
  final int overdue;

  factory ProjectAnalytics.fromJson(Map<String, dynamic> json) =>
      ProjectAnalytics(
        total: _toInt(json['total']),
        active: _toInt(json['active']),
        completed: _toInt(json['completed']),
        pending: _toInt(json['pending']),
        overdue: _toInt(json['overdue']),
      );
}

class RevenueAnalytics {
  const RevenueAnalytics({
    required this.available,
    required this.currency,
    required this.currentMonthRevenue,
    required this.previousMonthRevenue,
    required this.series,
  });

  final bool available;
  final String currency;
  final double currentMonthRevenue;
  final double previousMonthRevenue;
  final List<ChartPoint> series;

  factory RevenueAnalytics.fromJson(Map<String, dynamic> json) {
    final rawSeries = (json['series'] as List?) ?? const [];
    return RevenueAnalytics(
      available: json['available'] == true,
      currency: (json['currency'] ?? 'INR').toString(),
      currentMonthRevenue: _toDouble(json['currentMonthRevenue']),
      previousMonthRevenue: _toDouble(json['previousMonthRevenue']),
      series: rawSeries
          .whereType<Map>()
          .map(
            (e) => ChartPoint(
              label: (e['label'] ?? '').toString(),
              value: _toDouble(e['amount']),
            ),
          )
          .toList(),
    );
  }
}

class CompanyAnalytics {
  const CompanyAnalytics({
    required this.kpis,
    required this.employeeGrowth,
    required this.attendanceAnalytics,
    required this.leadsAnalytics,
    required this.projectAnalytics,
    required this.revenueAnalytics,
    this.companyName,
    this.userName,
  });

  final CompanyKpis kpis;
  final List<ChartPoint> employeeGrowth;
  final AttendanceAnalytics attendanceAnalytics;
  final LeadsAnalytics leadsAnalytics;
  final ProjectAnalytics projectAnalytics;
  final RevenueAnalytics revenueAnalytics;
  final String? companyName;
  final String? userName;

  factory CompanyAnalytics.fromJson(
    Map<String, dynamic> json, {
    String? companyName,
    String? userName,
  }) {
    final growthRaw = (json['employeeGrowth'] as List?) ?? const [];
    return CompanyAnalytics(
      kpis: CompanyKpis.fromJson(
        (json['kpis'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      employeeGrowth: growthRaw
          .whereType<Map>()
          .map(
            (e) => ChartPoint(
              label: (e['label'] ?? '').toString(),
              value: _toDouble(e['count']),
            ),
          )
          .toList(),
      attendanceAnalytics: AttendanceAnalytics.fromJson(
        (json['attendanceAnalytics'] as Map?)?.cast<String, dynamic>() ??
            const {},
      ),
      leadsAnalytics: LeadsAnalytics.fromJson(
        (json['leadsAnalytics'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      projectAnalytics: ProjectAnalytics.fromJson(
        (json['projectAnalytics'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      revenueAnalytics: RevenueAnalytics.fromJson(
        (json['revenueAnalytics'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      companyName: companyName,
      userName: userName,
    );
  }
}

int _toInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double _toDouble(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
double? _toDoubleOrNull(dynamic v) =>
    v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
