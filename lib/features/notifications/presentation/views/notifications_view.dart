import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';

import '../../../../core/employee_push_notifications.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../routes/route_names.dart';
import '../../../dashboard/presentation/providers/company_analytics_provider.dart';

class NotificationsView extends ConsumerStatefulWidget {
  const NotificationsView({super.key});
  @override
  ConsumerState<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends ConsumerState<NotificationsView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  StreamSubscription<void>? _pushSub;

  bool loading = true;
  bool requestsLoading = true;
  bool busy = false;
  String? error;
  String? requestsError;
  String _filter = 'ALL';

  List<Map<String, dynamic>> rows = [];
  List<Map<String, dynamic>> requests = [];
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _pushSub = EmployeePushNotifications.instance.onNotificationReceived
        .listen((_) {
      if (mounted) {
        load();
        loadRequests();
        ref.invalidate(companyAnalyticsProvider);
      }
    });
    load();
    loadRequests();
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await ref.read(dioProvider).get<Object?>(
            '/notifications',
            queryParameters: {'page': 1, 'limit': 50},
          );
      final body = response.data;
      final payload =
          body is Map && body['data'] is Map ? body['data'] as Map : body;
      final items = payload is Map && payload['data'] is List
          ? payload['data'] as List
          : payload is Map && payload['items'] is List
              ? payload['items'] as List
              : payload is List
                  ? payload
                  : const [];
      if (!mounted || generation != _loadGeneration) return;
      setState(
        () => rows = items
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
      );
    } on DioException catch (e) {
      if (mounted && generation == _loadGeneration) {
        setState(
          () => error = (e.error is AppFailure
                  ? e.error! as AppFailure
                  : AppFailure.fromDio(e))
              .message,
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> loadRequests() async {
    setState(() {
      requestsLoading = true;
      requestsError = null;
    });
    try {
      final response =
          await ref.read(dioProvider).get<Object?>('/company-admin/requests');
      final body = response.data;
      final payload =
          body is Map && body['data'] is Map ? body['data'] as Map : body;
      final items = payload is Map && payload['items'] is List
          ? payload['items'] as List
          : const [];
      if (!mounted) return;
      setState(() {
        requests = items
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } on DioException catch (e) {
      if (mounted) {
        setState(
          () => requestsError = (e.error is AppFailure
                  ? e.error! as AppFailure
                  : AppFailure.fromDio(e))
              .message,
        );
      }
    } catch (e) {
      if (mounted) setState(() => requestsError = e.toString());
    } finally {
      if (mounted) setState(() => requestsLoading = false);
    }
  }

  bool unread(Map<String, dynamic> row) => row['isRead'] == false;

  Future<void> markAll() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await ref.read(dioProvider).patch<Object?>('/notifications/read-all');
      if (mounted) {
        setState(() {
          rows = rows.map((row) => {...row, 'isRead': true}).toList();
        });
        ref.invalidate(companyAnalyticsProvider);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> markRead(Map<String, dynamic> row) async {
    final id = row['id'];
    if (id == null || !unread(row)) return;
    try {
      await ref.read(dioProvider).patch<Object?>('/notifications/$id/read');
      if (mounted) {
        setState(() {
          rows = rows
              .map((item) =>
                  item['id'] == id ? {...item, 'isRead': true} : item)
              .toList();
        });
        ref.invalidate(companyAnalyticsProvider);
      }
    } catch (_) {}
  }

  Future<void> deleteNotification(Map<String, dynamic> row) async {
    final id = row['id'];
    if (id == null) return;
    try {
      await ref.read(dioProvider).delete<Object?>('/notifications/$id');
      if (mounted) {
        setState(() {
          rows = rows.where((item) => item['id'] != id).toList();
        });
        ref.invalidate(companyAnalyticsProvider);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete notification: $e')),
        );
      }
    }
  }

  void _openRelatedRecord(Map<String, dynamic> row) {
    final type = (row['type'] ?? row['module'] ?? '').toString().toUpperCase();
    String featureId = 'reports';
    String featureTitle = 'Reports';
    if (type.contains('LEAVE') || type.contains('ATTENDANCE') || type.contains('OVERTIME')) {
      featureId = 'attendance-leaves';
      featureTitle = 'Attendance & Leaves';
    } else if (type.contains('PROJECT') || type.contains('TASK') || type.contains('ISSUE')) {
      featureId = 'projects';
      featureTitle = 'Projects';
    } else if (type.contains('LEAD') || type.contains('CRM')) {
      featureId = 'crm-leads';
      featureTitle = 'CRM & Leads';
    } else if (type.contains('EMPLOYEE')) {
      featureId = 'employees';
      featureTitle = 'Employees';
    } else if (type.contains('TEAM')) {
      featureId = 'teams';
      featureTitle = 'Teams';
    }
    context.goNamed(
      RouteNames.feature,
      pathParameters: {'id': featureId},
      extra: featureTitle,
    );
  }

  Future<void> _decideRequest(
    Map<String, dynamic> reqItem,
    String action,
  ) async {
    String reason = '';
    if (action == 'REJECT' || action == 'REQUEST_INFO') {
      final result = await showDialog<String>(
        context: context,
        builder: (_) => _ReasonPromptDialog(
          title: action == 'REJECT'
              ? 'Reject Request'
              : 'Request Additional Info',
        ),
      );
      if (result == null || result.trim().isEmpty) return;
      reason = result.trim();
    }

    setState(() => busy = true);
    try {
      await ref.read(dioProvider).post<Object?>(
        '/company-admin/requests/${reqItem['requestType']}/${reqItem['id']}/decision',
        data: {'action': action, 'reason': reason},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Request updated ($action)')),
        );
        await loadRequests();
        ref.invalidate(companyAnalyticsProvider);
      }
    } on DioException catch (e) {
      if (mounted) {
        final msg = (e.error is AppFailure
                ? e.error! as AppFailure
                : AppFailure.fromDio(e))
            .message;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Map<String, dynamic>> get _filteredNotifications {
    return rows.where((r) {
      final type = (r['type'] ?? '').toString().toUpperCase();
      switch (_filter) {
        case 'UNREAD':
          return unread(r);
        case 'REQUESTS':
          return type.contains('REQUEST') || type.contains('LEAVE') || type.contains('OVERTIME');
        case 'APPROVALS':
          return type.contains('APPROVAL') || type.contains('DECISION');
        case 'SYSTEM':
          return type.contains('SYSTEM') || type.contains('ALERT') || type.contains('SECURITY');
        default:
          return true;
      }
    }).toList();
  }

  (IconData, Color) _iconAndColorForType(String type) {
    final t = type.toUpperCase();
    if (t.contains('LEAVE') || t.contains('ATTENDANCE') || t.contains('OVERTIME')) {
      return (Remix.calendar_check_line, const Color(0xFFD97706));
    }
    if (t.contains('PROJECT') || t.contains('TASK') || t.contains('ISSUE')) {
      return (Remix.folder_chart_line, const Color(0xFF0284C7));
    }
    if (t.contains('LEAD') || t.contains('CRM')) {
      return (Remix.user_star_line, const Color(0xFF7C3AED));
    }
    if (t.contains('PAYMENT') || t.contains('FINANCE') || t.contains('EXPENSE')) {
      return (Remix.wallet_3_line, const Color(0xFF16A34A));
    }
    if (t.contains('REJECT') || t.contains('ALERT') || t.contains('ERROR')) {
      return (Remix.alarm_warning_line, const Color(0xFFDC2626));
    }
    return (Remix.notification_3_line, AppColors.primary);
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = rows.where(unread).length;
    final pendingReqCount =
        requests.where((r) => r['status'] == 'PENDING').length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text(
          'Notifications & Requests',
          style: AppTypography.inter(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Remix.arrow_left_line),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.goNamed(RouteNames.dashboard);
            }
          },
        ),
        actions: [
          if (unreadCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: busy ? null : markAll,
                icon: const Icon(Remix.check_double_line, size: 16),
                label: Text(
                  'Mark all read',
                  style: AppTypography.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (_, _) {
                final isNotif = _tabController.index == 0;
                return Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _tabSegment(
                        label: 'Notifications ($unreadCount)',
                        icon: Remix.notification_3_line,
                        selected: isNotif,
                        onTap: () => _tabController.animateTo(0),
                      ),
                      _tabSegment(
                        label: 'Requests ($pendingReqCount)',
                        icon: Remix.inbox_archive_line,
                        selected: !isNotif,
                        onTap: () => _tabController.animateTo(1),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildNotificationsTab(),
                _buildRequestsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabSegment({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? AppColors.primary : const Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.inter(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? AppColors.primary
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationsTab() {
    final items = _filteredNotifications;
    return Column(
      children: [
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                for (final f in const [
                  ('ALL', 'All'),
                  ('UNREAD', 'Unread'),
                  ('REQUESTS', 'Requests'),
                  ('APPROVALS', 'Approvals'),
                  ('SYSTEM', 'System Alerts'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _filter = f.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _filter == f.$1
                              ? AppColors.primary
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _filter == f.$1
                                ? AppColors.primary
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Text(
                          f.$2,
                          style: AppTypography.inter(
                            fontSize: 12,
                            fontWeight: _filter == f.$1
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: _filter == f.$1
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: load,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : items.isEmpty
                      ? const Center(
                          child: AppEmptyState(
                            title: 'No notifications',
                            message: 'You are all caught up.',
                          ),
                        )
                      : RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final row = items[index];
                              final isUnread = unread(row);
                              final type =
                                  (row['type'] ?? 'GENERAL').toString();
                              final (typeIcon, typeColor) =
                                  _iconAndColorForType(type);
                              final createdAt = DateTime.tryParse(
                                (row['createdAt'] ?? '').toString(),
                              );
                              final timeText = createdAt != null
                                  ? DateFormat('d MMM, hh:mm a')
                                      .format(createdAt.toLocal())
                                  : '';
                              return Material(
                                color: isUnread
                                    ? const Color(0xFFF0FDF4)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () async {
                                    await markRead(row);
                                    if (mounted) _openRelatedRecord(row);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isUnread
                                            ? AppColors.primary
                                                .withValues(alpha: 0.35)
                                            : const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Stack(
                                          children: [
                                            Container(
                                              width: 38,
                                              height: 38,
                                              decoration: BoxDecoration(
                                                color: typeColor
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                              ),
                                              child: Icon(
                                                typeIcon,
                                                size: 18,
                                                color: typeColor,
                                              ),
                                            ),
                                            if (isUnread)
                                              Positioned(
                                                right: 0,
                                                top: 0,
                                                child: Container(
                                                  width: 9,
                                                  height: 9,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.primary,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: Colors.white,
                                                      width: 1.5,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                          0xFFF1F5F9),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      type,
                                                      style:
                                                          AppTypography.inter(
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: const Color(
                                                            0xFF475569),
                                                      ),
                                                    ),
                                                  ),
                                                  const Spacer(),
                                                  if (timeText.isNotEmpty)
                                                    Text(
                                                      timeText,
                                                      style:
                                                          AppTypography.inter(
                                                        fontSize: 10.5,
                                                        color: const Color(
                                                            0xFF64748B),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                (row['title'] ?? 'Notification')
                                                    .toString(),
                                                style: AppTypography.inter(
                                                  fontSize: 14,
                                                  fontWeight: isUnread
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                  color: AppColors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                (row['body'] ??
                                                        row['message'] ??
                                                        '')
                                                    .toString(),
                                                style: AppTypography.inter(
                                                  fontSize: 12.5,
                                                  color:
                                                      const Color(0xFF475569),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () => deleteNotification(row),
                                          child: const Padding(
                                            padding: EdgeInsets.all(4),
                                            child: Icon(
                                              Remix.delete_bin_6_line,
                                              size: 16,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildRequestsTab() {
    if (requestsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (requestsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(requestsError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: loadRequests,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (requests.isEmpty) {
      return const Center(
        child: AppEmptyState(
          title: 'No requests found',
          message: 'Pending leave, overtime, and project approvals appear here.',
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: loadRequests,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: requests.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, idx) {
          final item = requests[idx];
          final status = (item['status'] ?? 'PENDING').toString().toUpperCase();
          final isPending = status == 'PENDING';
          return Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        (item['sourceModule'] ?? 'Request').toString(),
                        style: AppTypography.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isPending
                            ? const Color(0xFFFEF3C7)
                            : status == 'APPROVED'
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        status,
                        style: AppTypography.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isPending
                              ? const Color(0xFF92400E)
                              : status == 'APPROVED'
                                  ? const Color(0xFF166534)
                                  : const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  (item['title'] ?? 'Request').toString(),
                  style: AppTypography.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${item['requesterName'] ?? ''} • ${item['description'] ?? ''}',
                  style: AppTypography.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
                if (item['decisionReason'] != null &&
                    item['decisionReason'].toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Note: ${item['decisionReason']}',
                    style: AppTypography.inter(
                      fontSize: 11.5,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ],
                if (isPending) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: busy
                              ? null
                              : () => _decideRequest(item, 'APPROVE'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                          ),
                          child: const Text('Approve'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => _decideRequest(item, 'REJECT'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFFECACA)),
                          ),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Request Info',
                        onPressed: busy
                            ? null
                            : () => _decideRequest(item, 'REQUEST_INFO'),
                        icon: const Icon(Remix.question_answer_line, size: 19),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ReasonPromptDialog extends StatefulWidget {
  const _ReasonPromptDialog({required this.title});

  final String title;

  @override
  State<_ReasonPromptDialog> createState() => _ReasonPromptDialogState();
}

class _ReasonPromptDialogState extends State<_ReasonPromptDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: 'Enter reason or instructions...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.isEmpty) return;
            Navigator.of(context).pop(text);
          },
          child: const Text('Submit'),
        ),
      ],
    );
  }
}
