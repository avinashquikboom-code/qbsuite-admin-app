import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_widgets.dart';
import 'task_issues_sheet.dart';

class TasksModuleView extends ConsumerStatefulWidget {
  const TasksModuleView({super.key});

  @override
  ConsumerState<TasksModuleView> createState() => _TasksModuleViewState();
}

class _TasksModuleViewState extends ConsumerState<TasksModuleView> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _statusFilter = 'ALL';
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _projects = [];

  static const _statusOptions = [
    ('ALL', 'All'),
    ('TODO', 'To Do'),
    ('ASSIGNED', 'Assigned'),
    ('IN_PROGRESS', 'In Progress'),
    ('IN_REVIEW', 'In Review'),
    ('COMPLETED', 'Completed'),
  ];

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

  List<Map<String, dynamic>> _extractList(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    final map = _unwrap(raw);
    final list = map['items'] ?? map['data'] ?? map['records'];
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  String _errMessage(Object e) {
    if (e is DioException) {
      return (e.error is AppFailure
              ? e.error! as AppFailure
              : AppFailure.fromDio(e))
          .message;
    }
    return e.toString();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>(
          '/hrm/projects/tasks',
          queryParameters: {'page': 1, 'limit': 100},
        ),
        ref
            .read(dioProvider)
            .get<Object?>(
              '/hrm/projects',
              queryParameters: {'page': 1, 'limit': 100},
            )
            .catchError(
              (_) => Response<Object?>(
                requestOptions: RequestOptions(path: '/hrm/projects'),
                data: null,
              ),
            ),
      ]);
      if (!mounted) return;
      setState(() {
        _tasks = _extractList(res[0].data);
        _projects = _extractList(res[1].data);
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredTasks {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _tasks.where((t) {
      final status = (t['status'] ?? '').toString().toUpperCase();
      if (_statusFilter != 'ALL' && status != _statusFilter) return false;
      if (q.isEmpty) return true;
      final title = (t['title'] ?? '').toString().toLowerCase();
      final desc = (t['description'] ?? '').toString().toLowerCase();
      final proj = t['project'] is Map
          ? ((t['project'] as Map)['name'] ?? '').toString().toLowerCase()
          : '';
      final emp = t['assignedEmployee'] is Map
          ? '${(t['assignedEmployee'] as Map)['firstName'] ?? ''} ${(t['assignedEmployee'] as Map)['lastName'] ?? ''}'
              .toLowerCase()
          : '';
      return title.contains(q) ||
          desc.contains(q) ||
          proj.contains(q) ||
          emp.contains(q);
    }).toList();
  }

  Future<void> _updateTaskStatus(int taskId, String status) async {
    try {
      await ref.read(dioProvider).patch<Object?>(
        '/hrm/projects/tasks/$taskId',
        data: {'status': status},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Task marked as ${status.replaceAll('_', ' ')}')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errMessage(e))),
      );
    }
  }

  Future<void> _openCreateTaskSheet() async {
    if (_projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a project first before adding tasks.'),
        ),
      );
      return;
    }

    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int selectedProjectId = (_projects.first['id'] as num).toInt();
    String selectedPriority = 'MEDIUM';
    DateTime? dueDate;
    bool saving = false;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Create Task',
                        style: AppTypography.inter(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Remix.close_line),
                        onPressed: () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: selectedProjectId,
                    decoration: const InputDecoration(
                      labelText: 'Project',
                      border: OutlineInputBorder(),
                    ),
                    items: _projects
                        .map(
                          (p) => DropdownMenuItem<int>(
                            value: (p['id'] as num).toInt(),
                            child: Text(
                              (p['name'] ?? 'Project #${p['id']}').toString(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setSheetState(() => selectedProjectId = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Task Title *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedPriority,
                          decoration: const InputDecoration(
                            labelText: 'Priority',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'LOW', child: Text('Low')),
                            DropdownMenuItem(
                              value: 'MEDIUM',
                              child: Text('Medium'),
                            ),
                            DropdownMenuItem(
                              value: 'HIGH',
                              child: Text('High'),
                            ),
                            DropdownMenuItem(
                              value: 'CRITICAL',
                              child: Text('Critical'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setSheetState(() => selectedPriority = v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Remix.calendar_line, size: 16),
                          label: Text(
                            dueDate == null
                                ? 'Due Date'
                                : DateFormat('dd MMM').format(dueDate!),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate:
                                  dueDate ?? DateTime.now().add(const Duration(days: 3)),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setSheetState(() => dueDate = picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (titleCtrl.text.trim().isEmpty) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text('Task title is required.'),
                                  ),
                                );
                                return;
                              }
                              setSheetState(() => saving = true);
                              try {
                                await ref.read(dioProvider).post<Object?>(
                                  '/hrm/projects/tasks',
                                  data: {
                                    'projectId': selectedProjectId,
                                    'title': titleCtrl.text.trim(),
                                    if (descCtrl.text.trim().isNotEmpty)
                                      'description': descCtrl.text.trim(),
                                    'priority': selectedPriority,
                                    if (dueDate != null)
                                      'dueDate': dueDate!.toIso8601String(),
                                  },
                                );
                                if (ctx.mounted) Navigator.pop(ctx, true);
                              } catch (e) {
                                setSheetState(() => saving = false);
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(_errMessage(e))),
                                  );
                                }
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Create Task'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    titleCtrl.dispose();
    descCtrl.dispose();

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Task created successfully.')),
      );
      await _load();
    }
  }

  void _openTaskDetails(Map<String, dynamic> task) {
    final id = (task['id'] as num?)?.toInt();
    final projectId =
        (task['projectId'] as num?)?.toInt() ??
        (task['project'] is Map
            ? ((task['project'] as Map)['id'] as num?)?.toInt()
            : null);
    final title = (task['title'] ?? 'Untitled Task').toString();
    final desc = (task['description'] ?? '').toString();
    final status = (task['status'] ?? 'TODO').toString().toUpperCase();
    final priority = (task['priority'] ?? 'MEDIUM').toString().toUpperCase();
    final project = task['project'] is Map
        ? ((task['project'] as Map)['name'] ?? '').toString()
        : '';
    final assignee = task['assignedEmployee'] is Map
        ? '${(task['assignedEmployee'] as Map)['firstName'] ?? ''} ${(task['assignedEmployee'] as Map)['lastName'] ?? ''}'
            .trim()
        : 'Unassigned';
    final dueRaw = task['dueDate']?.toString();
    final dueFormatted = dueRaw != null && DateTime.tryParse(dueRaw) != null
        ? DateFormat('dd MMM yyyy').format(DateTime.parse(dueRaw).toLocal())
        : 'No due date';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: status == 'COMPLETED' ? 0.78 : 0.5,
        minChildSize: 0.4,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollCtrl) => SingleChildScrollView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: AppTypography.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  _StatusBadge(status: status),
                ],
              ),
              if (project.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Project: $project',
                  style: AppTypography.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  desc,
                  style: AppTypography.inter(
                    fontSize: 13.5,
                    color: const Color(0xFF475569),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _InfoChip(icon: Remix.user_3_line, label: assignee),
                  _InfoChip(icon: Remix.flag_line, label: priority),
                  _InfoChip(icon: Remix.calendar_line, label: dueFormatted),
                ],
              ),
              if (id != null) ...[
                const SizedBox(height: 18),
                Text(
                  'Update Status',
                  style: AppTypography.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['TODO', 'IN_PROGRESS', 'IN_REVIEW', 'COMPLETED']
                      .map(
                        (st) => ChoiceChip(
                          label: Text(st.replaceAll('_', ' ')),
                          selected: status == st,
                          onSelected: (selected) {
                            if (!selected || status == st) return;
                            Navigator.pop(ctx);
                            _updateTaskStatus(id, st);
                          },
                        ),
                      )
                      .toList(),
                ),
              ],
              if (status == 'COMPLETED' && id != null && projectId != null) ...[
                const SizedBox(height: 18),
                TaskIssuesSection(
                  taskId: id,
                  projectId: projectId,
                  onChanged: _load,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTasks;
    final completedCount = _tasks
        .where((t) => (t['status'] ?? '').toString().toUpperCase() == 'COMPLETED')
        .length;
    final inProgressCount = _tasks
        .where(
          (t) => (t['status'] ?? '').toString().toUpperCase() == 'IN_PROGRESS',
        )
        .length;

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _load,
          color: AppColors.primary,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Summary Strip
                    Row(
                      children: [
                        _KpiTile(
                          label: 'Total Tasks',
                          value: '${_tasks.length}',
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        _KpiTile(
                          label: 'In Progress',
                          value: '$inProgressCount',
                          color: const Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 8),
                        _KpiTile(
                          label: 'Completed',
                          value: '$completedCount',
                          color: const Color(0xFF16A34A),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Search
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search tasks, projects, assignees...',
                        prefixIcon: const Icon(Remix.search_line, size: 18),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Status filter pills
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _statusOptions.map((opt) {
                          final selected = _statusFilter == opt.$1;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(opt.$2),
                              selected: selected,
                              selectedColor:
                                  AppColors.primary.withValues(alpha: 0.14),
                              labelStyle: AppTypography.inter(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.textPrimary,
                              ),
                              onSelected: (_) =>
                                  setState(() => _statusFilter = opt.$1),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: AppLoader()),
                      )
                    else if (_error != null)
                      AppErrorWidget(message: _error!, onRetry: _load)
                    else if (filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: AppEmptyState(
                          title: 'No tasks found',
                        ),
                      )
                    else
                      ...filtered.map((task) {
                        final title = (task['title'] ?? 'Untitled').toString();
                        final status =
                            (task['status'] ?? 'TODO').toString().toUpperCase();
                        final priority = (task['priority'] ?? 'MEDIUM')
                            .toString()
                            .toUpperCase();
                        final projName = task['project'] is Map
                            ? ((task['project'] as Map)['name'] ?? '').toString()
                            : '';
                        final empName = task['assignedEmployee'] is Map
                            ? '${(task['assignedEmployee'] as Map)['firstName'] ?? ''} ${(task['assignedEmployee'] as Map)['lastName'] ?? ''}'
                                .trim()
                            : 'Unassigned';
                        final dueRaw = task['dueDate']?.toString();
                        final dueStr =
                            dueRaw != null && DateTime.tryParse(dueRaw) != null
                                ? DateFormat('dd MMM')
                                    .format(DateTime.parse(dueRaw).toLocal())
                                : 'No due date';

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _openTaskDetails(task),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: AppTypography.inter(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _StatusBadge(status: status),
                                    ],
                                  ),
                                  if (projName.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      projName,
                                      style: AppTypography.inter(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Icon(
                                        Remix.user_3_line,
                                        size: 13.5,
                                        color: const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          empName.isEmpty
                                              ? 'Unassigned'
                                              : empName,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.inter(
                                            fontSize: 12,
                                            color: const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                      _PriorityPill(priority: priority),
                                      if ((task['_count']?['reportedIssues'] ?? 0) > 0) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEE2E2),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '${task['_count']['reportedIssues']} issue${task['_count']['reportedIssues'] == 1 ? '' : 's'}',
                                            style: AppTypography.inter(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFFB91C1C),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(width: 8),
                                      Icon(
                                        Remix.calendar_line,
                                        size: 13.5,
                                        color: const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        dueStr,
                                        style: AppTypography.inter(
                                          fontSize: 12,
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
                      }),
                  ]),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            onPressed: _openCreateTaskSheet,
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Remix.add_line),
            label: const Text('New Task'),
          ),
        ),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: AppTypography.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.inter(
                fontSize: 11,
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

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'COMPLETED' => (const Color(0xFFDCFCE7), const Color(0xFF166534)),
      'IN_PROGRESS' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
      'IN_REVIEW' => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
      'BLOCKED' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
      _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: AppTypography.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _PriorityPill extends StatelessWidget {
  const _PriorityPill({required this.priority});
  final String priority;

  @override
  Widget build(BuildContext context) {
    final color = switch (priority) {
      'CRITICAL' || 'URGENT' => const Color(0xFFDC2626),
      'HIGH' => const Color(0xFFD97706),
      'LOW' => const Color(0xFF16A34A),
      _ => const Color(0xFF2563EB),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        priority,
        style: AppTypography.inter(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF64748B)),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTypography.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
