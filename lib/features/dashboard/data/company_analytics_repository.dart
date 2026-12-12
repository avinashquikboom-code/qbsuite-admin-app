import 'package:dio/dio.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/logging/dev_logger.dart';
import '../domain/company_analytics.dart';

class CompanyAnalyticsRepository {
  CompanyAnalyticsRepository(this._dio);

  final Dio _dio;

  Future<CompanyAnalytics> fetchAnalytics({
    String range = '6m',
    String attendanceRange = 'daily',
  }) async {
    final sw = Stopwatch()..start();
    try {
      // Use /auth/profile (same as Web Admin Panel) so SUPER_ADMIN always gets name & company.
      final profileFuture = _dio.get<Object?>('/auth/profile').catchError(
            (_) => Response<Object?>(
              requestOptions: RequestOptions(path: '/auth/profile'),
              data: null,
            ),
          );

      try {
        final analyticsRes = await _dio.get<Object?>(
          '/company-admin/analytics',
          queryParameters: {
            'range': range,
            'attendanceRange': attendanceRange,
          },
        );
        DevLogger.info(
          'DASHBOARD_ANALYTICS',
          'GET /company-admin/analytics status=${analyticsRes.statusCode} durationMs=${sw.elapsedMilliseconds}',
        );
        final analyticsBody = _unwrapMap(analyticsRes.data);
        final profileBody = _unwrapMap((await profileFuture).data);
        return _buildFromAnalytics(analyticsBody, profileBody);
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        DevLogger.warn(
          'DASHBOARD_ANALYTICS',
          'GET /company-admin/analytics failed status=$code durationMs=${sw.elapsedMilliseconds} — querying Web Admin Panel endpoints',
          error: e.message,
        );
        if (code == 404 || code == 403) {
          return await _fetchFromWebAdminEndpoints(
            profileFuture: profileFuture,
            range: range,
            attendanceRange: attendanceRange,
          );
        }
        rethrow;
      }
    } on DioException catch (error) {
      throw error.error is AppFailure
          ? error.error!
          : AppFailure.fromDio(error);
    } on FormatException catch (e) {
      throw AppFailure('Invalid dashboard response format: ${e.message}');
    }
  }

  Future<CompanyAnalytics> _fetchFromWebAdminEndpoints({
    required Future<Response<Object?>> profileFuture,
    required String range,
    required String attendanceRange,
  }) async {
    final now = DateTime.now();

    Response<Object?> emptyResp(String path) => Response<Object?>(
          requestOptions: RequestOptions(path: path),
          data: null,
        );

    final todayIso =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final results = await Future.wait([
      _dio
          .get<Object?>('/admin/dashboard/summary')
          .catchError((_) => emptyResp('/admin/dashboard/summary')),
      _dio
          .get<Object?>('/employees', queryParameters: {'page': 1, 'limit': 100})
          .catchError((_) => emptyResp('/employees')),
      _dio
          .get<Object?>('/hrm/projects', queryParameters: {'page': 1, 'limit': 100})
          .catchError((_) => emptyResp('/hrm/projects')),
      _dio
          .get<Object?>('/leads', queryParameters: {'page': 1, 'limit': 100})
          .catchError((_) => emptyResp('/leads')),
      _dio
          .get<Object?>(
            '/admin/hrms/live-dashboard',
            queryParameters: {
              'date': todayIso,
              'period': attendanceRange == 'weekly' ? 'week' : 'today',
            },
          )
          .catchError((_) => emptyResp('/admin/hrms/live-dashboard')),
      _dio
          .get<Object?>('/notifications/unread-count')
          .catchError((_) => emptyResp('/notifications/unread-count')),
      _dio
          .get<Object?>('/teams', queryParameters: {'page': 1, 'limit': 100})
          .catchError((_) => emptyResp('/teams')),
      _dio
          .get<Object?>('/leaves', queryParameters: {'page': 1, 'limit': 50, 'status': 'PENDING'})
          .catchError((_) => emptyResp('/leaves')),
      profileFuture,
    ]);

    final summaryMap = _unwrapMap(results[0].data);
    final employeesMap = _unwrapMap(results[1].data);
    final projectsMap = _unwrapMap(results[2].data);
    final leadsMap = _unwrapMap(results[3].data);
    final liveHrmsMap = _unwrapMap(results[4].data);
    final unreadMap = _unwrapMap(results[5].data);
    final teamsMap = _unwrapMap(results[6].data);
    final leavesMap = _unwrapMap(results[7].data);
    final profileBody = _unwrapMap(results[8].data);

    final monthsCount = range == '12m' ? 12 : 6;
    const monthNames = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final buckets = <({DateTime start, DateTime end, String label})>[];
    for (int i = monthsCount - 1; i >= 0; i--) {
      final start = DateTime(now.year, now.month - i, 1);
      final end = DateTime(start.year, start.month + 1, 1);
      buckets.add((start: start, end: end, label: monthNames[start.month - 1]));
    }

    // 1. Employees (/employees)
    final empList = _extractList(results[1].data, employeesMap);
    final totalEmployees = _toInt(
      employeesMap['total'] ??
          _nested(employeesMap, ['pagination', 'total']) ??
          _nested(summaryMap, ['employees', 'total']) ??
          empList.length,
    );
    final activeEmployees = empList.isNotEmpty
        ? empList
            .where((e) => (e['status'] ?? 'ACTIVE').toString().toUpperCase() == 'ACTIVE')
            .length
        : _toInt(_nested(summaryMap, ['employees', 'active']) ?? totalEmployees);

    final employeeGrowth = buckets.map((b) {
      final count = empList.where((e) {
        final dt = DateTime.tryParse(
          (e['joiningDate'] ?? e['createdAt'] ?? '').toString(),
        );
        return dt != null && dt.isBefore(b.end);
      }).length;
      return {'label': b.label, 'count': count};
    }).toList();

    final curEmp =
        employeeGrowth.isNotEmpty ? (employeeGrowth.last['count'] as int) : 0;
    final prevEmp = employeeGrowth.length >= 2
        ? (employeeGrowth[employeeGrowth.length - 2]['count'] as int)
        : 0;
    final employeeGrowthPercent = prevEmp > 0
        ? double.parse((((curEmp - prevEmp) / prevEmp) * 100).toStringAsFixed(1))
        : null;

    // 2. Attendance (/admin/hrms/live-dashboard)
    var effectiveLiveHrms = liveHrmsMap;
    if ((effectiveLiveHrms['employees'] is! List ||
            (effectiveLiveHrms['employees'] as List).isEmpty) &&
        empList.isNotEmpty) {
      final firstCustId = empList.first['customerId'] ??
          (empList.first['customer'] is Map
              ? (empList.first['customer'] as Map)['id']
              : null);
      if (firstCustId != null) {
        try {
          final retryRes = await _dio.get<Object?>(
            '/admin/hrms/live-dashboard',
            queryParameters: {
              'customerId': firstCustId,
              'date': todayIso,
              'period': attendanceRange == 'weekly' ? 'week' : 'today',
            },
          );
          final retried = _unwrapMap(retryRes.data);
          if (retried.isNotEmpty) effectiveLiveHrms = retried;
        } catch (_) {}
      }
    }

    final liveSummary = effectiveLiveHrms['summary'] is Map
        ? Map<String, dynamic>.from(effectiveLiveHrms['summary'] as Map)
        : effectiveLiveHrms;
    final periodAtt = (attendanceRange == 'weekly' &&
            effectiveLiveHrms['periodAttendance'] is Map)
        ? Map<String, dynamic>.from(
            effectiveLiveHrms['periodAttendance'] as Map,
          )
        : liveSummary;
    final todayPresent = _toInt(
      liveSummary['present'] ?? liveSummary['presentCount'] ?? liveSummary['checkedIn'],
    );
    final todayLate = _toInt(liveSummary['late'] ?? liveSummary['lateCount']);
    final present = _toInt(
      periodAtt['present'] ?? periodAtt['presentCount'] ?? periodAtt['checkedIn'],
    );
    final late = _toInt(periodAtt['late'] ?? periodAtt['lateCount']);
    final absent = _toInt(periodAtt['absent'] ?? periodAtt['absentCount']);
    final onLeave = _toInt(periodAtt['onLeave'] ?? periodAtt['leaveCount']);

    // 3. CRM Leads (/leads)
    final leadList = _extractList(results[3].data, leadsMap);
    final totalLeads = _toInt(
      leadsMap['total'] ??
          _nested(leadsMap, ['pagination', 'total']) ??
          _nested(summaryMap, ['leads', 'total']) ??
          leadList.length,
    );
    int won = 0;
    int lost = 0;
    int pending = 0;
    int converted = 0;
    for (final l in leadList) {
      final st = (l['status'] ?? '').toString().toUpperCase();
      if (l['convertedAt'] != null || st == 'CONVERTED') converted++;
      if (st == 'WON' || st == 'CLOSED_WON') {
        won++;
      } else if (st == 'LOST' || st == 'CLOSED_LOST' || st == 'REJECTED') {
        lost++;
      } else {
        pending++;
      }
    }
    final leadTrend = buckets.map((b) {
      final cnt = leadList.where((l) {
        final dt = DateTime.tryParse((l['createdAt'] ?? '').toString());
        return dt != null && !dt.isBefore(b.start) && dt.isBefore(b.end);
      }).length;
      return {'label': b.label, 'count': cnt};
    }).toList();

    final curLeads =
        leadTrend.isNotEmpty ? (leadTrend.last['count'] as int) : 0;
    final prevLeads = leadTrend.length >= 2
        ? (leadTrend[leadTrend.length - 2]['count'] as int)
        : 0;
    final leadsGrowthPercent = prevLeads > 0
        ? double.parse(
            (((curLeads - prevLeads) / prevLeads) * 100).toStringAsFixed(1),
          )
        : null;

    // 4. Projects (/hrm/projects)
    final projectList = _extractList(results[2].data, projectsMap);
    final totalProjects = _toInt(
      projectsMap['total'] ??
          _nested(projectsMap, ['pagination', 'total']) ??
          projectList.length,
    );
    int projActive = 0;
    int projCompleted = 0;
    int projPending = 0;
    int projOverdue = 0;
    for (final p in projectList) {
      final st = (p['status'] ?? '').toString().toUpperCase();
      final endDt = DateTime.tryParse((p['expectedEndDate'] ?? '').toString());
      if (st == 'COMPLETED') {
        projCompleted++;
      } else if (st == 'PLANNING' || st == 'UPCOMING' || st == 'ON_HOLD') {
        projPending++;
      } else {
        projActive++;
      }
      if (st != 'COMPLETED' &&
          st != 'CANCELLED' &&
          endDt != null &&
          endDt.isBefore(now)) {
        projOverdue++;
      }
    }

    // 5. Teams & Pending Leaves & Unread
    final teamsList = _extractList(results[6].data, teamsMap);
    final activeTeams = _toInt(
      teamsMap['total'] ??
          _nested(teamsMap, ['pagination', 'total']) ??
          teamsList.length,
    );
    final leavesList = _extractList(results[7].data, leavesMap);
    final pendingLeavesCount = _toInt(
      leavesMap['total'] ??
          _nested(leavesMap, ['pagination', 'total']) ??
          leavesList.length,
    );
    final unreadCount = _toInt(
      unreadMap['count'] ?? unreadMap['unreadCount'] ?? unreadMap['total'],
    );

    final normalizedJson = <String, dynamic>{
      'kpis': {
        'totalUsers': totalEmployees,
        'totalEmployees': totalEmployees,
        'activeEmployees': activeEmployees,
        'activeTeams': activeTeams,
        'totalProjects': totalProjects,
        'activeProjects': projActive,
        'totalCrmLeads': totalLeads,
        'attendanceToday': todayPresent + todayLate,
        'pendingLeaveRequests': pendingLeavesCount,
        'unreadNotifications': unreadCount,
        'employeeGrowthPercent': employeeGrowthPercent,
        'leadsGrowthPercent': leadsGrowthPercent,
      },
      'employeeGrowth': employeeGrowth,
      'attendanceAnalytics': {
        'range': attendanceRange,
        'present': present,
        'absent': absent,
        'late': late,
        'onLeave': onLeave,
      },
      'leadsAnalytics': {
        'total': totalLeads,
        'won': won,
        'lost': lost,
        'pending': pending,
        'converted': converted,
        'trend': leadTrend,
      },
      'projectAnalytics': {
        'total': totalProjects,
        'active': projActive,
        'completed': projCompleted,
        'pending': projPending,
        'overdue': projOverdue,
      },
      'revenueAnalytics': {'available': false},
    };

    return _buildFromAnalytics(normalizedJson, profileBody);
  }

  CompanyAnalytics _buildFromAnalytics(
    Map<String, dynamic> analyticsBody,
    Map<String, dynamic> profileBody,
  ) {
    final user = profileBody['user'] is Map
        ? Map<String, dynamic>.from(profileBody['user'] as Map)
        : profileBody;
    final company = profileBody['company'] is Map
        ? Map<String, dynamic>.from(profileBody['company'] as Map)
        : (user['customer'] is Map
            ? Map<String, dynamic>.from(user['customer'] as Map)
            : null);
    final companyName = company?['name']?.toString();
    final userName = [user['firstName'], user['lastName']]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .join(' ');

    return CompanyAnalytics.fromJson(
      analyticsBody,
      companyName: companyName,
      userName: userName.isNotEmpty ? userName : null,
    );
  }

  List<Map<String, dynamic>> _extractList(
    dynamic raw,
    Map<String, dynamic> unwrapped,
  ) {
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    final list = unwrapped['items'] ??
        unwrapped['data'] ??
        unwrapped['records'] ??
        unwrapped['leads'] ??
        unwrapped['projects'] ??
        unwrapped['employees'] ??
        unwrapped['teams'];
    if (list is List) {
      return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  Map<String, dynamic> _unwrapMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw['data'] is Map) {
        return Map<String, dynamic>.from(raw['data'] as Map);
      }
      return raw;
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      if (map['data'] is Map) {
        return Map<String, dynamic>.from(map['data'] as Map);
      }
      return map;
    }
    return const {};
  }
}

dynamic _nested(Map<String, dynamic> map, List<String> path) {
  dynamic cur = map;
  for (final k in path) {
    if (cur is Map && cur.containsKey(k)) {
      cur = cur[k];
    } else {
      return null;
    }
  }
  return cur;
}

int _toInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
