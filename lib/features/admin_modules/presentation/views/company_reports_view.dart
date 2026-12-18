import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:remixicon/remixicon.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_widgets.dart';

enum _ReportCategory {
  overview('Overview', 'dashboard', Remix.dashboard_line),
  employees('Employees', 'employees', Remix.team_line),
  tasks('Tasks', 'tasks', Remix.task_line),
  issues('Issues & Bugs', 'issues', Remix.bug_line),
  projects('Projects', 'projects', Remix.folder_chart_line),
  attendance('Attendance', 'attendance', Remix.calendar_check_line),
  workSessions('Work Sessions', 'work-sessions', Remix.timer_line),
  teamsDepts('Teams & Dept', 'teams', Remix.group_line);

  const _ReportCategory(this.label, this.endpoint, this.icon);
  final String label;
  final String endpoint;
  final IconData icon;
}

class CompanyReportsView extends ConsumerStatefulWidget {
  const CompanyReportsView({super.key});

  @override
  ConsumerState<CompanyReportsView> createState() => _CompanyReportsViewState();
}

class _CompanyReportsViewState extends ConsumerState<CompanyReportsView> {
  final _searchCtrl = TextEditingController();
  _ReportCategory _category = _ReportCategory.overview;
  bool _loading = true;
  bool _exporting = false;
  String? _error;

  DateTime? _startDate;
  DateTime? _endDate;
  String _statusFilter = 'ALL';
  String _periodFilter = 'weekly';
  bool _showDepartments = false;
  int _page = 1;
  int _totalPages = 1;
  int _totalRecords = 0;

  Map<String, dynamic> _dashboard = const {};
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _unwrap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : raw;
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      return map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : map;
    }
    return const {};
  }

  String _errMsg(Object e) {
    if (e is DioException) {
      return (e.error is AppFailure
              ? e.error! as AppFailure
              : AppFailure.fromDio(e))
          .message;
    }
    return e.toString();
  }

  Map<String, dynamic> _buildQueryParams({bool includePagination = true}) {
    final fmt = DateFormat('yyyy-MM-dd');
    return <String, dynamic>{
      if (_startDate != null) 'startDate': fmt.format(_startDate!),
      if (_endDate != null) 'endDate': fmt.format(_endDate!),
      if (_searchCtrl.text.trim().isNotEmpty)
        'search': _searchCtrl.text.trim(),
      if (_statusFilter != 'ALL') 'status': _statusFilter,
      if (_category == _ReportCategory.attendance ||
          _category == _ReportCategory.workSessions)
        'period': _periodFilter,
      if (includePagination) 'page': _page,
      if (includePagination) 'limit': 20,
    };
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final dio = ref.read(dioProvider);
      if (_category == _ReportCategory.overview) {
        final res = await dio.get<Object?>(
          '/company-admin/reports/dashboard',
          queryParameters: _buildQueryParams(includePagination: false),
        );
        if (!mounted) return;
        setState(() {
          _dashboard = _unwrap(res.data);
          _items = [];
          _totalPages = 1;
          _totalRecords = 0;
        });
      } else {
        final endpoint = _category == _ReportCategory.teamsDepts
            ? (_showDepartments ? 'departments' : 'teams')
            : _category.endpoint;
        final res = await dio.get<Object?>(
          '/company-admin/reports/$endpoint',
          queryParameters: _buildQueryParams(),
        );
        final map = _unwrap(res.data);
        final rawItems = map['items'] ?? map['data'];
        final list = rawItems is List
            ? rawItems
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
        final pag = map['pagination'] is Map
            ? Map<String, dynamic>.from(map['pagination'] as Map)
            : const <String, dynamic>{};
        if (!mounted) return;
        setState(() {
          _items = list;
          _totalPages = (pag['totalPages'] as num?)?.toInt() ?? 1;
          _totalRecords = (pag['total'] as num?)?.toInt() ?? list.length;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _errMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2022),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : null,
    );
    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
        _page = 1;
      });
      await _load();
    }
  }

  Future<void> _exportReport(String format) async {
    final exportType = _category == _ReportCategory.overview
        ? 'employees'
        : _category == _ReportCategory.teamsDepts
            ? (_showDepartments ? 'departments' : 'teams')
            : _category.endpoint;

    setState(() => _exporting = true);
    try {
      final res = await ref.read(dioProvider).get<List<int>>(
        '/company-admin/reports/export',
        queryParameters: {
          'type': exportType,
          'format': format,
          ..._buildQueryParams(includePagination: false),
        },
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = res.data;
      if (bytes == null || bytes.isEmpty) {
        throw const AppFailure('Empty export file returned.');
      }
      final dir = await getTemporaryDirectory();
      final ext = format == 'pdf' ? 'pdf' : 'xlsx';
      final file = File(
        '${dir.path}/${exportType}_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await file.writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: '${_category.label} Report ($ext)',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errMsg(e))),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _fmtDuration(dynamic secondsRaw) {
    final sec = (secondsRaw as num?)?.toInt() ?? 0;
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _fmtDate(dynamic raw) {
    if (raw == null) return '—';
    final dt = DateTime.tryParse(raw.toString());
    if (dt == null) return raw.toString();
    return DateFormat('dd MMM yyyy').format(dt.toLocal());
  }

  void _openItemDetails(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (item['name'] ??
                        item['title'] ??
                        item['employeeName'] ??
                        'Report Record')
                    .toString(),
                style: AppTypography.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ...item.entries.map(
                (e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Text(
                          e.key,
                          style: AppTypography.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${e.value ?? '—'}',
                          style: AppTypography.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Category Selector
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _ReportCategory.values.map((cat) {
                      final selected = _category == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(
                            cat.icon,
                            size: 15,
                            color: selected
                                ? AppColors.primary
                                : const Color(0xFF64748B),
                          ),
                          label: Text(cat.label),
                          selected: selected,
                          selectedColor:
                              AppColors.primary.withValues(alpha: 0.14),
                          labelStyle: AppTypography.inter(
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _category = cat;
                              _statusFilter = 'ALL';
                              _page = 1;
                            });
                            _load();
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),

                // Search & Action Bar
                Row(
                  children: [
                    if (_category != _ReportCategory.overview)
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onSubmitted: (_) {
                            _page = 1;
                            _load();
                          },
                          decoration: InputDecoration(
                            hintText: 'Search ${_category.label.toLowerCase()}...',
                            prefixIcon: const Icon(Remix.search_line, size: 17),
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: AppColors.border),
                            ),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: Text(
                          'Company Overview',
                          style: AppTypography.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      onPressed: _pickDateRange,
                      tooltip: 'Date Range',
                      icon: Icon(
                        Remix.calendar_2_line,
                        size: 18,
                        color: (_startDate != null)
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      enabled: !_exporting,
                      onSelected: _exportReport,
                      tooltip: 'Export Report',
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'pdf',
                          child: Row(
                            children: [
                              Icon(Remix.file_pdf_2_line, size: 16),
                              SizedBox(width: 8),
                              Text('Export PDF'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'xlsx',
                          child: Row(
                            children: [
                              Icon(Remix.file_excel_2_line, size: 16),
                              SizedBox(width: 8),
                              Text('Export Excel'),
                            ],
                          ),
                        ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_exporting)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            else
                              const Icon(
                                Remix.download_2_line,
                                size: 15,
                                color: Colors.white,
                              ),
                            const SizedBox(width: 5),
                            Text(
                              'Export',
                              style: AppTypography.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (_startDate != null && _endDate != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Chip(
                        label: Text(
                          '${DateFormat('dd MMM').format(_startDate!)} - ${DateFormat('dd MMM yyyy').format(_endDate!)}',
                          style: AppTypography.inter(fontSize: 11.5),
                        ),
                        onDeleted: () {
                          setState(() {
                            _startDate = null;
                            _endDate = null;
                            _page = 1;
                          });
                          _load();
                        },
                      ),
                    ],
                  ),
                ],

                if (_category == _ReportCategory.teamsDepts) ...[
                  const SizedBox(height: 10),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Teams')),
                      ButtonSegment(value: true, label: Text('Departments')),
                    ],
                    selected: {_showDepartments},
                    onSelectionChanged: (sel) {
                      setState(() {
                        _showDepartments = sel.first;
                        _page = 1;
                      });
                      _load();
                    },
                  ),
                ],

                if (_category == _ReportCategory.attendance ||
                    _category == _ReportCategory.workSessions) ...[
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'daily', label: Text('Daily')),
                      ButtonSegment(value: 'weekly', label: Text('Weekly')),
                      ButtonSegment(value: 'monthly', label: Text('Monthly')),
                    ],
                    selected: {_periodFilter},
                    onSelectionChanged: (sel) {
                      setState(() {
                        _periodFilter = sel.first;
                        _page = 1;
                      });
                      _load();
                    },
                  ),
                ],

                const SizedBox(height: 12),

                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: AppLoader()),
                  )
                else if (_error != null)
                  AppErrorWidget(message: _error!, onRetry: _load)
                else if (_category == _ReportCategory.overview)
                  _buildOverview()
                else if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: AppEmptyState(
                      title: 'No report records found',
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Showing ${_items.length} of $_totalRecords records (Page $_page/$_totalPages)',
                      style: AppTypography.inter(
                        fontSize: 11.5,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ),
                  ..._items.map(_buildItemCard),
                  if (_totalPages > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          OutlinedButton(
                            onPressed: _page > 1
                                ? () {
                                    setState(() => _page--);
                                    _load();
                                  }
                                : null,
                            child: const Text('Previous'),
                          ),
                          Text(
                            'Page $_page of $_totalPages',
                            style: AppTypography.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _page < _totalPages
                                ? () {
                                    setState(() => _page++);
                                    _load();
                                  }
                                : null,
                            child: const Text('Next'),
                          ),
                        ],
                      ),
                    ),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview() {
    final s = _dashboard['summary'] is Map
        ? Map<String, dynamic>.from(_dashboard['summary'] as Map)
        : const <String, dynamic>{};
    final att = s['attendanceSummary'] is Map
        ? Map<String, dynamic>.from(s['attendanceSummary'] as Map)
        : const <String, dynamic>{};
    final ws = s['workSessions'] is Map
        ? Map<String, dynamic>.from(s['workSessions'] as Map)
        : const <String, dynamic>{};

    final cards = [
      ('Total Employees', '${s['totalEmployees'] ?? 0}', '${s['activeEmployees'] ?? 0} active', AppColors.primary),
      ('Active Projects', '${s['activeProjects'] ?? 0}', '${s['totalProjects'] ?? 0} total', const Color(0xFF2563EB)),
      ('Total Tasks', '${s['totalTasks'] ?? 0}', '${s['completedTasks'] ?? 0} completed • ${s['pendingTasks'] ?? 0} pending', const Color(0xFF7C3AED)),
      ('Open Issues', '${s['openIssues'] ?? 0}', '${s['resolvedIssues'] ?? 0} resolved', const Color(0xFFDC2626)),
      ('Attendance Today', '${att['present'] ?? 0} Present', '${att['late'] ?? 0} late • ${att['absent'] ?? 0} absent', const Color(0xFF16A34A)),
      ('Work Sessions', '${ws['total'] ?? 0}', '${_fmtDuration(ws['totalActiveSeconds'])} active', const Color(0xFFD97706)),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.4,
      ),
      itemCount: cards.length,
      itemBuilder: (_, idx) {
        final c = cards[idx];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                c.$1,
                style: AppTypography.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF64748B),
                ),
              ),
              Text(
                c.$2,
                style: AppTypography.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: c.$4,
                ),
              ),
              Text(
                c.$3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.inter(
                  fontSize: 11,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildItemCard(Map<String, dynamic> item) {
    String title = '';
    String subtitle = '';
    String trailing = '';

    switch (_category) {
      case _ReportCategory.employees:
        title = (item['name'] ?? 'Employee').toString();
        subtitle =
            '${item['department']} • ${item['designation']} • ${item['completedTasks']}/${item['totalTasks']} tasks';
        trailing = _fmtDuration(item['activeWorkSeconds']);
        break;
      case _ReportCategory.tasks:
        title = '#${item['id']} · ${item['title']}';
        subtitle =
            '${item['project']} • ${item['assignedEmployee']} • Due ${_fmtDate(item['dueDate'])}';
        trailing = (item['status'] ?? '').toString().replaceAll('_', ' ');
        break;
      case _ReportCategory.issues:
        title = '#${item['id']} · ${item['title']}';
        subtitle =
            '${item['project']} • ${item['assignedDeveloper']} • ${item['attachmentsCount'] ?? 0} files';
        trailing = (item['status'] ?? '').toString().replaceAll('_', ' ');
        break;
      case _ReportCategory.projects:
        title = '${item['name']} (${item['code'] ?? ''})';
        subtitle =
            '${item['completedTasks']}/${item['totalTasks']} tasks • ${item['openIssues']} open issues';
        trailing = '${item['completionPercent'] ?? 0}%';
        break;
      case _ReportCategory.attendance:
        title = '${item['employeeName']} (${item['date']})';
        subtitle =
            '${item['department']} • Worked ${item['workingMinutes'] ?? 0}m${item['isLate'] == true ? ' • Late' : ''}';
        trailing = (item['status'] ?? '').toString().replaceAll('_', ' ');
        break;
      case _ReportCategory.workSessions:
        title = '${item['employeeName']} • ${item['project']}';
        subtitle =
            '${item['task']} • Active ${_fmtDuration(item['activeWorkSeconds'])} • Paused ${_fmtDuration(item['pauseSeconds'])}';
        trailing = (item['status'] ?? '').toString().replaceAll('_', ' ');
        break;
      case _ReportCategory.teamsDepts:
        title = (item['name'] ?? 'Group').toString();
        subtitle = _showDepartments
            ? '${item['employeesCount']} employees • ${item['completedTasks']}/${item['totalTasks']} tasks'
            : '${item['membersCount']} members • ${item['projectsCount']} projects • ${item['completedTasks']}/${item['totalTasks']} tasks';
        trailing =
            '${item['completionRate'] ?? item['taskCompletionRate'] ?? 0}%';
        break;
      case _ReportCategory.overview:
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openItemDetails(item),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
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
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  trailing,
                  style: AppTypography.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
