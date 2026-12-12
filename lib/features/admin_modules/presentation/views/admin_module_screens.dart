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
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  final map = _unwrap(raw);
  final list = map['items'] ??
      map['data'] ??
      map['records'] ??
      map['leads'] ??
      map['customers'];
  if (list is List) {
    return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}

String _errMessage(Object e) {
  if (e is DioException) {
    return (e.error is AppFailure ? e.error! as AppFailure : AppFailure.fromDio(e))
        .message;
  }
  return e.toString();
}

// ---------------------------------------------------------------------------
// 1. EMPLOYEES SCREEN (GET /employees, /employees/:id, /departments)
// ---------------------------------------------------------------------------
class EmployeesModuleView extends ConsumerStatefulWidget {
  const EmployeesModuleView({super.key});
  @override
  ConsumerState<EmployeesModuleView> createState() =>
      _EmployeesModuleViewState();
}

class _EmployeesModuleViewState extends ConsumerState<EmployeesModuleView> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _status = 'ALL';
  String _selectedDepartment = 'ALL';
  String _selectedDesignation = 'ALL';
  String _sortBy = 'NAME_ASC';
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

  int get _activeFilterCount {
    int count = 0;
    if (_status != 'ALL') count++;
    if (_selectedDepartment != 'ALL') count++;
    if (_selectedDesignation != 'ALL') count++;
    if (_sortBy != 'NAME_ASC') count++;
    return count;
  }

  void _resetFilters() {
    final statusChanged = _status != 'ALL';
    setState(() {
      _status = 'ALL';
      _selectedDepartment = 'ALL';
      _selectedDesignation = 'ALL';
      _sortBy = 'NAME_ASC';
    });
    if (statusChanged) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(dioProvider).get<Object?>(
        '/employees',
        queryParameters: {
          'page': 1,
          'limit': 100,
          if (_status != 'ALL') 'status': _status,
          if (_searchCtrl.text.trim().isNotEmpty) 'search': _searchCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() => _items = _extractList(res.data));
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFilterSheet(
    List<String> departments,
    List<String> designations,
  ) async {
    final result = await showModalBottomSheet<_EmployeeFilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _EmployeeFilterSheet(
        initialStatus: _status,
        initialDepartment: _selectedDepartment,
        initialDesignation: _selectedDesignation,
        initialSortBy: _sortBy,
        departments: departments,
        designations: designations,
      ),
    );
    if (result == null || !mounted) return;
    final statusChanged = result.status != _status;
    setState(() {
      _status = result.status;
      _selectedDepartment = result.department;
      _selectedDesignation = result.designation;
      _sortBy = result.sortBy;
    });
    if (statusChanged) {
      _load();
    }
  }

  Future<void> _openAddSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _EmployeeFormSheet(),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee added successfully')),
      );
      _load();
    }
  }

  Future<void> _openEditSheet(Map<String, dynamic> emp) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _EmployeeFormSheet(initialEmployee: emp),
    );
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee updated successfully')),
      );
      _load();
    }
  }

  Future<void> _confirmAndDelete(Map<String, dynamic> emp) async {
    final name = [emp['firstName'], emp['lastName']]
        .where((x) => x != null && '$x'.isNotEmpty)
        .join(' ');
    final displayName = name.isNotEmpty ? name : (emp['email'] ?? 'this employee').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Delete Employee',
          style: AppTypography.inter(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Remove $displayName from the active directory? Historical records will be retained.',
          style: AppTypography.inter(
            fontSize: 13.5,
            color: const Color(0xFF475569),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(dioProvider).delete<Object?>('/employees/${emp['id']}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$displayName removed')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errMessage(e)),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _openDetail(Map<String, dynamic> emp) async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => _EmployeeDetailSheet(
        employeeId: emp['id'],
        summary: emp,
        onEdit: () {
          Navigator.of(sheetCtx).pop();
          _openEditSheet(emp);
        },
        onDelete: () {
          Navigator.of(sheetCtx).pop();
          _confirmAndDelete(emp);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final departments = <String>{'ALL'};
    final designations = <String>{'ALL'};
    int activeCount = 0;
    int inactiveCount = 0;
    for (final e in _items) {
      final st = (e['status'] ?? 'ACTIVE').toString().toUpperCase();
      if (st == 'ACTIVE') {
        activeCount++;
      } else {
        inactiveCount++;
      }
      final deptName = e['department'] is Map
          ? (e['department'] as Map)['name']?.toString().trim()
          : null;
      if (deptName != null && deptName.isNotEmpty) {
        departments.add(deptName);
      }
      final desigName = e['designation'] is Map
          ? (e['designation'] as Map)['name']?.toString().trim()
          : null;
      if (desigName != null && desigName.isNotEmpty) {
        designations.add(desigName);
      }
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final visibleItems = _items.where((e) {
      if (_selectedDepartment != 'ALL') {
        final deptName = e['department'] is Map
            ? (e['department'] as Map)['name']?.toString().trim()
            : null;
        if (deptName != _selectedDepartment) return false;
      }
      if (_selectedDesignation != 'ALL') {
        final desigName = e['designation'] is Map
            ? (e['designation'] as Map)['name']?.toString().trim()
            : null;
        if (desigName != _selectedDesignation) return false;
      }
      if (q.isNotEmpty) {
        final fullName = [e['firstName'], e['lastName']]
            .where((x) => x != null && '$x'.isNotEmpty)
            .join(' ')
            .toLowerCase();
        final code = (e['employeeCode'] ?? '').toString().toLowerCase();
        final email = (e['email'] ?? '').toString().toLowerCase();
        if (!fullName.contains(q) && !code.contains(q) && !email.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    visibleItems.sort((a, b) {
      String nameOf(Map<String, dynamic> m) =>
          [m['firstName'], m['lastName']].where((x) => x != null).join(' ').toLowerCase();
      switch (_sortBy) {
        case 'NAME_DESC':
          return nameOf(b).compareTo(nameOf(a));
        case 'CODE_ASC':
          return (a['employeeCode'] ?? '')
              .toString()
              .compareTo((b['employeeCode'] ?? '').toString());
        case 'NEWEST':
          return (b['joiningDate'] ?? b['createdAt'] ?? '')
              .toString()
              .compareTo((a['joiningDate'] ?? a['createdAt'] ?? '').toString());
        case 'NAME_ASC':
        default:
          return nameOf(a).compareTo(nameOf(b));
      }
    });

    final deptList = departments.toList();
    final desigList = designations.toList();
    final activeFilters = _activeFilterCount;

    return Stack(
      children: [
        Column(
          children: [
        // Top Search, Summary & Filter Header
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Interactive Summary Strip
              Row(
                children: [
                  _EmpStatPill(
                    label: 'Total',
                    count: _items.length,
                    color: AppColors.textPrimary,
                    bg: const Color(0xFFF1F5F9),
                    selected: _status == 'ALL',
                    onTap: () {
                      if (_status != 'ALL') {
                        setState(() => _status = 'ALL');
                        _load();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  _EmpStatPill(
                    label: 'Active',
                    count: activeCount,
                    color: const Color(0xFF166534),
                    bg: const Color(0xFFDCFCE7),
                    selected: _status == 'ACTIVE',
                    onTap: () {
                      if (_status != 'ACTIVE') {
                        setState(() => _status = 'ACTIVE');
                        _load();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  _EmpStatPill(
                    label: 'Inactive',
                    count: inactiveCount,
                    color: const Color(0xFF991B1B),
                    bg: const Color(0xFFFEE2E2),
                    selected: _status == 'INACTIVE',
                    onTap: () {
                      if (_status != 'INACTIVE') {
                        setState(() => _status = 'INACTIVE');
                        _load();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Search + Filter Button Row
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _searchCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _load(),
                        onChanged: (_) => setState(() {}),
                        style: AppTypography.inter(
                          fontSize: 13.5,
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search name, ID, or email...',
                          hintStyle: AppTypography.inter(
                            fontSize: 13,
                            color: const Color(0xFF94A3B8),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          prefixIcon: const Icon(
                            Remix.search_line,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Remix.close_circle_fill,
                                    size: 18,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    _load();
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.primary.withValues(alpha: 0.6),
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _openFilterSheet(deptList, desigList),
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: activeFilters > 0
                            ? AppColors.primary.withValues(alpha: 0.1)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: activeFilters > 0
                              ? AppColors.primary.withValues(alpha: 0.4)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Remix.equalizer_line,
                            size: 18,
                            color: activeFilters > 0
                                ? AppColors.primary
                                : const Color(0xFF475569),
                          ),
                          if (activeFilters > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$activeFilters',
                                style: AppTypography.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Department Quick Filter Pills
              if (deptList.length > 1) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: deptList.map((dept) {
                      final selected = _selectedDepartment == dept;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () =>
                              setState(() => _selectedDepartment = dept),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: selected
                                    ? AppColors.primary
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              dept == 'ALL' ? 'All Departments' : dept,
                              style: AppTypography.inter(
                                fontSize: 12,
                                fontWeight:
                                    selected ? FontWeight.w700 : FontWeight.w600,
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
              // Active Filter Summary Bar
              if (activeFilters > 0 || q.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'Showing ${visibleItems.length} of ${_items.length}',
                      style: AppTypography.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    const Spacer(),
                    if (activeFilters > 0)
                      GestureDetector(
                        onTap: _resetFilters,
                        child: Text(
                          'Reset filters',
                          style: AppTypography.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AppErrorWidget(message: _error!, onRetry: _load)
                  : visibleItems.isEmpty
                      ? const AppEmptyState(
                          title: 'No employees found',
                          message: 'Try adjusting your search or filter.',
                        )
                      : RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                            itemCount: visibleItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              final e = visibleItems[idx];
                              final name = [e['firstName'], e['lastName']]
                                  .where((x) => x != null && '$x'.isNotEmpty)
                                  .join(' ');
                              final dept = e['department'] is Map
                                  ? (e['department'] as Map)['name']?.toString()
                                  : null;
                              final desig = e['designation'] is Map
                                  ? (e['designation'] as Map)['name']?.toString()
                                  : null;
                              final st = (e['status'] ?? 'ACTIVE').toString();
                              final isActive = st.toUpperCase() == 'ACTIVE';
                              final code = (e['employeeCode'] ?? '').toString();
                              final email = (e['email'] ?? '').toString();

                              return Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _openDetail(e),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                          color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Stack(
                                          children: [
                                            CircleAvatar(
                                              radius: 22,
                                              backgroundColor: AppColors.primary
                                                  .withValues(alpha: 0.12),
                                              child: Text(
                                                name.isNotEmpty
                                                    ? name[0].toUpperCase()
                                                    : 'E',
                                                style: AppTypography.inter(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.primary,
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
                                                  color: isActive
                                                      ? const Color(0xFF16A34A)
                                                      : const Color(0xFF94A3B8),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white,
                                                    width: 2,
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
                                                  Expanded(
                                                    child: Text(
                                                      name.isNotEmpty
                                                          ? name
                                                          : email,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: AppTypography.inter(
                                                        fontSize: 14.5,
                                                        fontWeight: FontWeight.w700,
                                                        color: AppColors.textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  _StatusBadge(status: st),
                                                  const SizedBox(width: 4),
                                                  InkWell(
                                                    borderRadius: BorderRadius.circular(8),
                                                    onTap: () => _openEditSheet(e),
                                                    child: Padding(
                                                      padding: const EdgeInsets.all(4),
                                                      child: Icon(
                                                        Remix.edit_line,
                                                        size: 16,
                                                        color: AppColors.primary,
                                                      ),
                                                    ),
                                                  ),
                                                  InkWell(
                                                    borderRadius: BorderRadius.circular(8),
                                                    onTap: () => _confirmAndDelete(e),
                                                    child: const Padding(
                                                      padding: EdgeInsets.all(4),
                                                      child: Icon(
                                                        Remix.delete_bin_6_line,
                                                        size: 16,
                                                        color: Color(0xFFDC2626),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  if (code.isNotEmpty)
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFF1F5F9),
                                                        borderRadius:
                                                            BorderRadius.circular(6),
                                                      ),
                                                      child: Text(
                                                        code,
                                                        style: AppTypography.inter(
                                                          fontSize: 10.5,
                                                          fontWeight: FontWeight.w700,
                                                          color:
                                                              const Color(0xFF334155),
                                                        ),
                                                      ),
                                                    ),
                                                  Text(
                                                    [desig, dept]
                                                        .where((x) =>
                                                            x != null && x.isNotEmpty)
                                                        .join(' • '),
                                                    style: AppTypography.inter(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w500,
                                                      color: const Color(0xFF64748B),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (email.isNotEmpty) ...[
                                                const SizedBox(height: 5),
                                                Row(
                                                  children: [
                                                    const Icon(
                                                      Remix.mail_line,
                                                      size: 13,
                                                      color: Color(0xFF94A3B8),
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Expanded(
                                                      child: Text(
                                                        email,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: AppTypography.inter(
                                                          fontSize: 11.5,
                                                          color: const Color(
                                                              0xFF64748B),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ],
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
    ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add_employee_fab',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 3,
            onPressed: _openAddSheet,
            icon: const Icon(Remix.user_add_line, size: 18),
            label: Text(
              'Add Employee',
              style: AppTypography.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmpStatPill extends StatelessWidget {
  const _EmpStatPill({
    required this.label,
    required this.count,
    required this.color,
    required this.bg,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final int count;
  final Color color;
  final Color bg;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.65) : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: AppTypography.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmployeeFilterResult {
  const _EmployeeFilterResult({
    required this.status,
    required this.department,
    required this.designation,
    required this.sortBy,
  });

  final String status;
  final String department;
  final String designation;
  final String sortBy;
}

class _EmployeeFilterSheet extends StatefulWidget {
  const _EmployeeFilterSheet({
    required this.initialStatus,
    required this.initialDepartment,
    required this.initialDesignation,
    required this.initialSortBy,
    required this.departments,
    required this.designations,
  });

  final String initialStatus;
  final String initialDepartment;
  final String initialDesignation;
  final String initialSortBy;
  final List<String> departments;
  final List<String> designations;

  @override
  State<_EmployeeFilterSheet> createState() => _EmployeeFilterSheetState();
}

class _EmployeeFilterSheetState extends State<_EmployeeFilterSheet> {
  late String _status = widget.initialStatus;
  late String _department = widget.initialDepartment;
  late String _designation = widget.initialDesignation;
  late String _sortBy = widget.initialSortBy;

  static const _sortOptions = [
    ('NAME_ASC', 'Name (A–Z)'),
    ('NAME_DESC', 'Name (Z–A)'),
    ('CODE_ASC', 'Employee ID'),
    ('NEWEST', 'Newest Joined'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Filter & Sort',
                    style: AppTypography.inter(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _status = 'ALL';
                        _department = 'ALL';
                        _designation = 'ALL';
                        _sortBy = 'NAME_ASC';
                      });
                    },
                    child: Text(
                      'Reset',
                      style: AppTypography.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _filterSectionTitle('Status'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    ('ALL', 'All'),
                    ('ACTIVE', 'Active'),
                    ('INACTIVE', 'Inactive'),
                  ].map((item) {
                    final selected = _status == item.$1;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _status = item.$1),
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
                          child: Center(
                            child: Text(
                              item.$2,
                              style: AppTypography.inter(
                                fontSize: 12.5,
                                fontWeight:
                                    selected ? FontWeight.w700 : FontWeight.w600,
                                color: selected
                                    ? AppColors.primary
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (widget.departments.length > 1) ...[
                const SizedBox(height: 16),
                _filterSectionTitle('Department'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.departments.map((dept) {
                    final selected = _department == dept;
                    return _sheetPill(
                      label: dept == 'ALL' ? 'All Departments' : dept,
                      selected: selected,
                      onTap: () => setState(() => _department = dept),
                    );
                  }).toList(),
                ),
              ],
              if (widget.designations.length > 1) ...[
                const SizedBox(height: 16),
                _filterSectionTitle('Designation'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.designations.map((desig) {
                    final selected = _designation == desig;
                    return _sheetPill(
                      label: desig == 'ALL' ? 'All Designations' : desig,
                      selected: selected,
                      onTap: () => setState(() => _designation = desig),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 16),
              _filterSectionTitle('Sort By'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _sortOptions.map((opt) {
                  final selected = _sortBy == opt.$1;
                  return _sheetPill(
                    label: opt.$2,
                    selected: selected,
                    onTap: () => setState(() => _sortBy = opt.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop(
                      _EmployeeFilterResult(
                        status: _status,
                        department: _department,
                        designation: _designation,
                        sortBy: _sortBy,
                      ),
                    );
                  },
                  child: Text(
                    'Apply Filters',
                    style: AppTypography.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterSectionTitle(String title) {
    return Text(
      title,
      style: AppTypography.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF475569),
      ),
    );
  }

  Widget _sheetPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.1)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.inter(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

class _EmployeeDetailSheet extends ConsumerWidget {
  const _EmployeeDetailSheet({
    required this.employeeId,
    required this.summary,
    this.onEdit,
    this.onDelete,
  });
  final dynamic employeeId;
  final Map<String, dynamic> summary;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<Response<Object?>>(
      future: ref.read(dioProvider).get<Object?>('/employees/$employeeId'),
      builder: (context, snap) {
        final data = snap.hasData ? _unwrap(snap.data!.data) : summary;
        final name = [data['firstName'], data['lastName']]
            .where((x) => x != null && '$x'.isNotEmpty)
            .join(' ');
        final dept = data['department'] is Map
            ? (data['department'] as Map)['name']?.toString()
            : null;
        final desig = data['designation'] is Map
            ? (data['designation'] as Map)['name']?.toString()
            : null;
        final joinDt = DateTime.tryParse((data['joiningDate'] ?? '').toString());
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'E',
                      style: AppTypography.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isNotEmpty ? name : 'Employee Details',
                          style: AppTypography.inter(
                              fontSize: 17.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${data['employeeCode'] ?? ''} • ${desig ?? '—'}',
                          style: AppTypography.inter(
                              fontSize: 12.5, color: const Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  _StatusBadge(status: '${data['status'] ?? 'ACTIVE'}'),
                ],
              ),
              const Divider(height: 24),
              _DetailRow(label: 'Department', value: dept ?? '—'),
              _DetailRow(label: 'Email', value: '${data['email'] ?? '—'}'),
              _DetailRow(label: 'Phone', value: '${data['phone'] ?? '—'}'),
              _DetailRow(
                  label: 'Branch / City',
                  value:
                      '${data['branch'] ?? data['city'] ?? 'Head Office'}'),
              _DetailRow(
                  label: 'Employment',
                  value: '${data['employmentType'] ?? 'FULL_TIME'}'),
              if (joinDt != null)
                _DetailRow(
                    label: 'Joined',
                    value: DateFormat('d MMM yyyy').format(joinDt.toLocal())),
              if (snap.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (onEdit != null || onDelete != null) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (onEdit != null)
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: BorderSide(
                                color: AppColors.primary.withValues(alpha: 0.45),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: onEdit,
                            icon: const Icon(Remix.edit_line, size: 17),
                            label: Text(
                              'Edit',
                              style: AppTypography.inter(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (onEdit != null && onDelete != null)
                      const SizedBox(width: 10),
                    if (onDelete != null)
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFDC2626),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: onDelete,
                            icon: const Icon(Remix.delete_bin_6_line, size: 17),
                            label: Text(
                              'Delete',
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
              ],
            ],
          ),
        );
      },
    );
  }
}

class _EmployeeFormSheet extends ConsumerStatefulWidget {
  const _EmployeeFormSheet({this.initialEmployee});

  final Map<String, dynamic>? initialEmployee;

  @override
  ConsumerState<_EmployeeFormSheet> createState() => _EmployeeFormSheetState();
}

class _EmployeeFormSheetState extends ConsumerState<_EmployeeFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _submitting = false;
  bool _mobileLoginEnabled = false;
  String? _error;
  int? _departmentId;
  int? _designationId;
  String _employmentType = 'FULL_TIME';
  String _workMode = 'IN_OFFICE';
  String _status = 'ACTIVE';

  List<Map<String, dynamic>> _departments = [];
  List<Map<String, dynamic>> _designations = [];

  bool get _isEdit => widget.initialEmployee != null;

  @override
  void initState() {
    super.initState();
    final emp = widget.initialEmployee;
    if (emp != null) {
      _firstNameCtrl.text = (emp['firstName'] ?? '').toString();
      _lastNameCtrl.text = (emp['lastName'] ?? '').toString();
      _emailCtrl.text = (emp['email'] ?? '').toString();
      _phoneCtrl.text = (emp['phone'] ?? '').toString();
      _cityCtrl.text = (emp['city'] ?? '').toString();
      _mobileLoginEnabled = emp['mobileLoginEnabled'] == true;
      final deptRaw = emp['departmentId'] ??
          (emp['department'] is Map ? (emp['department'] as Map)['id'] : null);
      _departmentId = deptRaw is int ? deptRaw : int.tryParse('$deptRaw');
      final desigRaw = emp['designationId'] ??
          (emp['designation'] is Map ? (emp['designation'] as Map)['id'] : null);
      _designationId = desigRaw is int ? desigRaw : int.tryParse('$desigRaw');
      final empType = (emp['employmentType'] ?? '').toString().toUpperCase();
      if (const ['FULL_TIME', 'PART_TIME', 'CONTRACT', 'INTERN'].contains(empType)) {
        _employmentType = empType;
      }
      final mode = (emp['workMode'] ?? '').toString().toUpperCase();
      if (const ['IN_OFFICE', 'HYBRID', 'FULLY_REMOTE'].contains(mode)) {
        _workMode = mode;
      }
      final st = (emp['status'] ?? 'ACTIVE').toString().toUpperCase();
      if (const ['ACTIVE', 'INACTIVE'].contains(st)) {
        _status = st;
      }
    }
    _loadLookups();
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _cityCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLookups() async {
    try {
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>('/departments'),
        ref.read(dioProvider).get<Object?>('/designations'),
      ]);
      if (!mounted) return;
      setState(() {
        _departments = _extractList(res[0].data);
        _designations = _extractList(res[1].data);
      });
    } catch (_) {
      // Optional lookups; user can still create employee without selecting them.
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final payload = <String, dynamic>{
        'firstName': _firstNameCtrl.text.trim(),
        'lastName': _lastNameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
        if (_cityCtrl.text.trim().isNotEmpty) 'city': _cityCtrl.text.trim(),
        if (_departmentId != null) 'departmentId': _departmentId,
        if (_designationId != null) 'designationId': _designationId,
        'employmentType': _employmentType,
        'workMode': _workMode,
        'status': _status,
        'mobileLoginEnabled': _mobileLoginEnabled,
        if (_mobileLoginEnabled && _passwordCtrl.text.isNotEmpty) ...{
          'password': _passwordCtrl.text,
          'confirmPassword': _confirmPasswordCtrl.text,
        },
      };
      if (_isEdit) {
        await ref.read(dioProvider).patch<Object?>(
              '/employees/${widget.initialEmployee!['id']}',
              data: payload,
            );
      } else {
        await ref.read(dioProvider).post<Object?>('/employees', data: payload);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = _errMessage(e));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _isEdit ? 'Edit Employee' : 'Add Employee',
                  style: AppTypography.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isEdit
                      ? (widget.initialEmployee?['employeeCode']?.toString().isNotEmpty == true
                          ? '${widget.initialEmployee!['employeeCode']} • Update employee details'
                          : 'Update employee details')
                      : 'Create a new employee record in the directory',
                  style: AppTypography.inter(
                    fontSize: 12.5,
                    color: const Color(0xFF64748B),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Text(
                      _error!,
                      style: AppTypography.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        controller: _firstNameCtrl,
                        label: 'First Name *',
                        hint: 'Rahul',
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildTextField(
                        controller: _lastNameCtrl,
                        label: 'Last Name *',
                        hint: 'Sharma',
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildTextField(
                  controller: _emailCtrl,
                  label: 'Email Address *',
                  hint: 'rahul.sharma@company.com',
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return 'Required';
                    if (!s.contains('@') || !s.contains('.')) {
                      return 'Enter a valid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        controller: _phoneCtrl,
                        label: 'Phone',
                        hint: '+91 9876543210',
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildTextField(
                        controller: _cityCtrl,
                        label: 'City',
                        hint: 'Mumbai',
                      ),
                    ),
                  ],
                ),
                if (_departments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: _departmentId,
                    decoration: _inputDecoration('Department'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Select Department'),
                      ),
                      ..._departments.map((d) {
                        final id = d['id'] is int
                            ? d['id'] as int
                            : int.tryParse('${d['id']}');
                        return DropdownMenuItem<int?>(
                          value: id,
                          child: Text('${d['name'] ?? 'Department'}'),
                        );
                      }),
                    ],
                    onChanged: (v) => setState(() => _departmentId = v),
                  ),
                ],
                if (_designations.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: _designationId,
                    decoration: _inputDecoration('Designation'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Select Designation'),
                      ),
                      ..._designations.map((d) {
                        final id = d['id'] is int
                            ? d['id'] as int
                            : int.tryParse('${d['id']}');
                        return DropdownMenuItem<int?>(
                          value: id,
                          child: Text('${d['name'] ?? 'Designation'}'),
                        );
                      }),
                    ],
                    onChanged: (v) => setState(() => _designationId = v),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _employmentType,
                        decoration: _inputDecoration('Employment'),
                        items: const [
                          DropdownMenuItem(value: 'FULL_TIME', child: Text('Full Time')),
                          DropdownMenuItem(value: 'PART_TIME', child: Text('Part Time')),
                          DropdownMenuItem(value: 'CONTRACT', child: Text('Contract')),
                          DropdownMenuItem(value: 'INTERN', child: Text('Intern')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _employmentType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _workMode,
                        decoration: _inputDecoration('Work Mode'),
                        items: const [
                          DropdownMenuItem(value: 'IN_OFFICE', child: Text('In Office')),
                          DropdownMenuItem(value: 'HYBRID', child: Text('Hybrid')),
                          DropdownMenuItem(value: 'FULLY_REMOTE', child: Text('Remote')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _workMode = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: _inputDecoration('Status'),
                    items: const [
                      DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                      DropdownMenuItem(value: 'INACTIVE', child: Text('Inactive')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  ),
                ],
                const SizedBox(height: 10),
                Material(
                  color: const Color(0xFFF8FAFC),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile.adaptive(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    title: Text(
                      'Enable Mobile App Login',
                      style: AppTypography.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    value: _mobileLoginEnabled,
                    activeTrackColor: AppColors.primary,
                    onChanged: (v) => setState(() => _mobileLoginEnabled = v),
                  ),
                ),
                if (_mobileLoginEnabled) ...[
                  const SizedBox(height: 10),
                  _buildTextField(
                    controller: _passwordCtrl,
                    label: _isEdit ? 'New Password (optional)' : 'Password *',
                    hint: _isEdit
                        ? 'Leave blank to keep existing'
                        : 'Minimum 6 characters',
                    obscureText: true,
                    validator: (v) {
                      if (!_mobileLoginEnabled) return null;
                      final s = v ?? '';
                      if (_isEdit && s.isEmpty) return null;
                      if (s.length < 6) return 'Min 6 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    controller: _confirmPasswordCtrl,
                    label: _isEdit
                        ? 'Confirm New Password'
                        : 'Confirm Password *',
                    hint: 'Re-enter password',
                    obscureText: true,
                    validator: (v) {
                      if (!_mobileLoginEnabled) return null;
                      if (_isEdit && _passwordCtrl.text.isEmpty) return null;
                      if (v != _passwordCtrl.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _isEdit ? 'Save Changes' : 'Create Employee',
                            style: AppTypography.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: AppTypography.inter(
        fontSize: 12.5,
        color: const Color(0xFF64748B),
      ),
      hintStyle: AppTypography.inter(
        fontSize: 12.5,
        color: const Color(0xFF94A3B8),
      ),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.primary, width: 1.4),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboardType,
    bool obscureText = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      validator: validator,
      style: AppTypography.inter(fontSize: 13.5, color: AppColors.textPrimary),
      decoration: _inputDecoration(label, hint: hint),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. PROJECTS SCREEN (GET /hrm/projects, POST /hrm/projects, team & member allocation)
// ---------------------------------------------------------------------------
class ProjectsModuleView extends ConsumerStatefulWidget {
  const ProjectsModuleView({super.key});
  @override
  ConsumerState<ProjectsModuleView> createState() => _ProjectsModuleViewState();
}

class _ProjectsModuleViewState extends ConsumerState<ProjectsModuleView> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _filter = 'ALL';
  List<Map<String, dynamic>> _projects = [];
  List<Map<String, dynamic>> _pendingApprovals = [];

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>(
          '/hrm/projects',
          queryParameters: {'page': 1, 'limit': 100},
        ),
        ref.read(dioProvider).get<Object?>('/hrm/projects/dashboard').catchError(
              (_) => Response<Object?>(
                requestOptions: RequestOptions(path: '/hrm/projects/dashboard'),
                data: null,
              ),
            ),
      ]);
      final projectsMap = _unwrap(res[0].data);
      final dash = _unwrap(res[1].data);
      final list = _extractList(res[0].data).isNotEmpty
          ? _extractList(res[0].data)
          : _extractList(projectsMap['projects'] ?? dash['projectProgress']);
      final pending = _extractList(dash['pendingApprovals']);

      if (!mounted) return;
      setState(() {
        _projects = list;
        _pendingApprovals = pending;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decideProject(int id, String action) async {
    try {
      await ref.read(dioProvider).post<Object?>(
        '/company-admin/requests/PROJECT_APPROVAL/$id/decision',
        data: {
          'action': action,
          'reason': action == 'REJECT' ? 'Rejected by Admin' : 'Approved',
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Project $action')),
        );
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  Future<void> _openAddProjectSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _AddProjectSheet(),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Project created successfully')),
      );
      _load();
    }
  }

  Future<void> _openProjectDetail(Map<String, dynamic> project) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ProjectDetailSheet(project: project),
    );
    if (changed == true && mounted) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    int activeCount = 0;
    int planningCount = 0;
    int completedCount = 0;
    for (final p in _projects) {
      final st = (p['status'] ?? '').toString().toUpperCase();
      if (st == 'ACTIVE' || st == 'IN_PROGRESS') activeCount++;
      if (st == 'PLANNING') planningCount++;
      if (st == 'COMPLETED') completedCount++;
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _projects.where((p) {
      final st = (p['status'] ?? '').toString().toUpperCase();
      if (_filter != 'ALL' && st != _filter) return false;
      if (q.isNotEmpty) {
        final name = (p['name'] ?? '').toString().toLowerCase();
        final code = (p['code'] ?? '').toString().toLowerCase();
        final client = (p['clientName'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !code.contains(q) && !client.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    return Stack(
      children: [
        Column(
          children: [
            // Top Summary, Search & Status Filters
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _EmpStatPill(
                        label: 'Total',
                        count: _projects.length,
                        color: AppColors.textPrimary,
                        bg: const Color(0xFFF1F5F9),
                        selected: _filter == 'ALL',
                        onTap: () => setState(() => _filter = 'ALL'),
                      ),
                      const SizedBox(width: 6),
                      _EmpStatPill(
                        label: 'Active',
                        count: activeCount,
                        color: const Color(0xFF166534),
                        bg: const Color(0xFFDCFCE7),
                        selected: _filter == 'ACTIVE',
                        onTap: () => setState(() => _filter = 'ACTIVE'),
                      ),
                      const SizedBox(width: 6),
                      _EmpStatPill(
                        label: 'Planning',
                        count: planningCount,
                        color: const Color(0xFF1D4ED8),
                        bg: const Color(0xFFDBEAFE),
                        selected: _filter == 'PLANNING',
                        onTap: () => setState(() => _filter = 'PLANNING'),
                      ),
                      const SizedBox(width: 6),
                      _EmpStatPill(
                        label: 'Done',
                        count: completedCount,
                        color: const Color(0xFF6D28D9),
                        bg: const Color(0xFFEDE9FE),
                        selected: _filter == 'COMPLETED',
                        onTap: () => setState(() => _filter = 'COMPLETED'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 44,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      style: AppTypography.inter(
                        fontSize: 13.5,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search project name, code, or client...',
                        hintStyle: AppTypography.inter(
                          fontSize: 13,
                          color: const Color(0xFF94A3B8),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        prefixIcon: const Icon(
                          Remix.search_line,
                          size: 18,
                          color: Color(0xFF64748B),
                        ),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Remix.close_circle_fill,
                                  size: 18,
                                  color: Color(0xFF94A3B8),
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppColors.primary.withValues(alpha: 0.6),
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ('ALL', 'All'),
                        ('ACTIVE', 'Active'),
                        ('PLANNING', 'Planning'),
                        ('COMPLETED', 'Completed'),
                        ('ON_HOLD', 'On Hold'),
                      ].map((item) {
                        final selected = _filter == item.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => setState(() => _filter = item.$1),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.primary
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.primary
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Text(
                                item.$2,
                                style: AppTypography.inter(
                                  fontSize: 12,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFF475569),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? AppErrorWidget(message: _error!, onRetry: _load)
                      : RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                            children: [
                              if (_pendingApprovals.isNotEmpty) ...[
                                Text(
                                  'Pending Project Approvals (${_pendingApprovals.length})',
                                  style: AppTypography.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ..._pendingApprovals.map(
                                  (p) => Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFBEB),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: const Color(0xFFFDE68A)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${p['name'] ?? 'Project'} (${p['code'] ?? ''})',
                                          style: AppTypography.inter(
                                              fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            FilledButton(
                                              onPressed: () => _decideProject(
                                                  int.parse('${p['id']}'),
                                                  'APPROVE'),
                                              style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      AppColors.primary),
                                              child: const Text('Approve'),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton(
                                              onPressed: () => _decideProject(
                                                  int.parse('${p['id']}'),
                                                  'REJECT'),
                                              child: const Text('Reject'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (filtered.isEmpty)
                                const AppEmptyState(
                                  title: 'No projects found',
                                  message:
                                      'Try adjusting your search or add a new project.',
                                )
                              else
                                ...filtered.map((p) {
                                  final progress = (p['progressPercent'] is num)
                                      ? (p['progressPercent'] as num).toDouble()
                                      : 0.0;
                                  final counts = p['_count'] is Map
                                      ? p['_count'] as Map
                                      : const {};
                                  final code = (p['code'] ?? '').toString();
                                  final client =
                                      (p['clientName'] ?? '').toString();
                                  final priority =
                                      (p['priority'] ?? 'MEDIUM').toString();
                                  final dueDt = DateTime.tryParse(
                                      (p['expectedEndDate'] ?? '').toString());
                                  final membersCount = counts['assignments'] ??
                                      (p['assignments'] is List
                                          ? (p['assignments'] as List).length
                                          : 0);
                                  final teamsCount = counts['projectTeams'] ??
                                      counts['teams'] ??
                                      (p['projectTeams'] is List
                                          ? (p['projectTeams'] as List).length
                                          : 0);

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Material(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(16),
                                        onTap: () => _openProjectDetail(p),
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border: Border.all(
                                                color: const Color(0xFFE2E8F0)),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    width: 40,
                                                    height: 40,
                                                    decoration: BoxDecoration(
                                                      color: AppColors.primary
                                                          .withValues(
                                                              alpha: 0.1),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                    ),
                                                    child: Icon(
                                                      Remix.folder_chart_line,
                                                      color: AppColors.primary,
                                                      size: 20,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Expanded(
                                                              child: Text(
                                                                '${p['name'] ?? 'Project'}',
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: AppTypography
                                                                    .inter(
                                                                  fontSize: 15,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color: AppColors
                                                                      .textPrimary,
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                width: 6),
                                                            _StatusBadge(
                                                              status:
                                                                  '${p['status'] ?? 'ACTIVE'}',
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(
                                                            height: 4),
                                                        Wrap(
                                                          spacing: 6,
                                                          runSpacing: 4,
                                                          crossAxisAlignment:
                                                              WrapCrossAlignment
                                                                  .center,
                                                          children: [
                                                            if (code.isNotEmpty)
                                                              Container(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  horizontal: 7,
                                                                  vertical: 2,
                                                                ),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: const Color(
                                                                      0xFFF1F5F9),
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              6),
                                                                ),
                                                                child: Text(
                                                                  code,
                                                                  style: AppTypography
                                                                      .inter(
                                                                    fontSize:
                                                                        10.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: const Color(
                                                                        0xFF334155),
                                                                  ),
                                                                ),
                                                              ),
                                                            _PriorityBadge(
                                                                priority:
                                                                    priority),
                                                            if (client
                                                                .isNotEmpty)
                                                              Text(
                                                                client,
                                                                style: AppTypography
                                                                    .inter(
                                                                  fontSize: 12,
                                                                  color: const Color(
                                                                      0xFF64748B),
                                                                ),
                                                              ),
                                                          ],
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 12),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: LinearProgressIndicator(
                                                      value: (progress / 100)
                                                          .clamp(0.0, 1.0),
                                                      backgroundColor:
                                                          const Color(
                                                              0xFFF1F5F9),
                                                      color: AppColors.primary,
                                                      minHeight: 6,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    '${progress.round()}%',
                                                    style: AppTypography.inter(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppColors
                                                          .textPrimary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 10),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 6,
                                                children: [
                                                  _ProjectMetaChip(
                                                    icon: Remix.task_line,
                                                    label:
                                                        '${counts['tasks'] ?? 0} Tasks',
                                                  ),
                                                  _ProjectMetaChip(
                                                    icon: Remix.team_line,
                                                    label:
                                                        '$teamsCount Teams',
                                                  ),
                                                  _ProjectMetaChip(
                                                    icon: Remix.user_line,
                                                    label:
                                                        '$membersCount Members',
                                                  ),
                                                  if (dueDt != null)
                                                    _ProjectMetaChip(
                                                      icon: Remix
                                                          .calendar_event_line,
                                                      label: DateFormat(
                                                              'd MMM')
                                                          .format(
                                                              dueDt.toLocal()),
                                                    ),
                                                ],
                                              ),
                                              const Divider(height: 20),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: OutlinedButton.icon(
                                                      style: OutlinedButton
                                                          .styleFrom(
                                                        foregroundColor:
                                                            AppColors.primary,
                                                        side: BorderSide(
                                                          color: AppColors
                                                              .primary
                                                              .withValues(
                                                                  alpha: 0.35),
                                                        ),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          vertical: 8,
                                                        ),
                                                        shape:
                                                            RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(10),
                                                        ),
                                                      ),
                                                      onPressed: () =>
                                                          _openProjectDetail(p),
                                                      icon: const Icon(
                                                        Remix.user_add_line,
                                                        size: 15,
                                                      ),
                                                      label: Text(
                                                        'Allocate Team & Members',
                                                        style:
                                                            AppTypography.inter(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              AppColors.primary,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                            ],
                          ),
                        ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add_project_fab',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 3,
            onPressed: _openAddProjectSheet,
            icon: const Icon(Remix.folder_add_line, size: 18),
            label: Text(
              'Add Project',
              style: AppTypography.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority});
  final String priority;

  @override
  Widget build(BuildContext context) {
    final p = priority.toUpperCase();
    Color fg = const Color(0xFF475569);
    Color bg = const Color(0xFFF1F5F9);
    if (p == 'CRITICAL' || p == 'HIGH') {
      fg = const Color(0xFFB91C1C);
      bg = const Color(0xFFFEE2E2);
    } else if (p == 'MEDIUM') {
      fg = const Color(0xFFB45309);
      bg = const Color(0xFFFEF3C7);
    } else if (p == 'LOW') {
      fg = const Color(0xFF15803D);
      bg = const Color(0xFFDCFCE7);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        p,
        style: AppTypography.inter(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _ProjectMetaChip extends StatelessWidget {
  const _ProjectMetaChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF64748B)),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTypography.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddProjectSheet extends ConsumerStatefulWidget {
  const _AddProjectSheet();

  @override
  ConsumerState<_AddProjectSheet> createState() => _AddProjectSheetState();
}

class _AddProjectSheetState extends ConsumerState<_AddProjectSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _clientCtrl = TextEditingController();
  final _typeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _priority = 'MEDIUM';
  DateTime? _startDate;
  DateTime? _expectedEndDate;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _clientCtrl.dispose();
    _typeCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isStart ? _startDate : _expectedEndDate) ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
      } else {
        _expectedEndDate = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final payload = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'code': _codeCtrl.text.trim().toUpperCase(),
        'priority': _priority,
        if (_clientCtrl.text.trim().isNotEmpty)
          'clientName': _clientCtrl.text.trim(),
        if (_typeCtrl.text.trim().isNotEmpty)
          'projectType': _typeCtrl.text.trim(),
        if (_descCtrl.text.trim().isNotEmpty)
          'description': _descCtrl.text.trim(),
        if (_startDate != null)
          'startDate': DateFormat('yyyy-MM-dd').format(_startDate!),
        if (_expectedEndDate != null)
          'expectedEndDate':
              DateFormat('yyyy-MM-dd').format(_expectedEndDate!),
      };
      await ref.read(dioProvider).post<Object?>('/hrm/projects', data: payload);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Create Project',
                  style: AppTypography.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Add a new project to allocate teams and members',
                  style: AppTypography.inter(
                    fontSize: 12.5,
                    color: const Color(0xFF64748B),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Text(
                      _error!,
                      style: AppTypography.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: _projInputDecoration('Project Name *',
                      hint: 'e.g. QB Suite Mobile'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null,
                        decoration: _projInputDecoration('Project Code *',
                            hint: 'PRJ-001'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _priority,
                        decoration: _projInputDecoration('Priority'),
                        items: const [
                          DropdownMenuItem(value: 'LOW', child: Text('Low')),
                          DropdownMenuItem(
                              value: 'MEDIUM', child: Text('Medium')),
                          DropdownMenuItem(value: 'HIGH', child: Text('High')),
                          DropdownMenuItem(
                              value: 'CRITICAL', child: Text('Critical')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _priority = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _clientCtrl,
                        decoration: _projInputDecoration('Client Name',
                            hint: 'Optional'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _typeCtrl,
                        decoration: _projInputDecoration('Project Type',
                            hint: 'Web / Mobile'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickDate(true),
                        child: InputDecorator(
                          decoration: _projInputDecoration('Start Date'),
                          child: Text(
                            _startDate == null
                                ? 'Select date'
                                : DateFormat('d MMM yyyy').format(_startDate!),
                            style: AppTypography.inter(
                              fontSize: 13,
                              color: _startDate == null
                                  ? const Color(0xFF94A3B8)
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickDate(false),
                        child: InputDecorator(
                          decoration: _projInputDecoration('Target End Date'),
                          child: Text(
                            _expectedEndDate == null
                                ? 'Select date'
                                : DateFormat('d MMM yyyy')
                                    .format(_expectedEndDate!),
                            style: AppTypography.inter(
                              fontSize: 13,
                              color: _expectedEndDate == null
                                  ? const Color(0xFF94A3B8)
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: _projInputDecoration('Description',
                      hint: 'Scope, goals, deliverables...'),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Create Project',
                            style: AppTypography.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _projInputDecoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: AppTypography.inter(
        fontSize: 12.5,
        color: const Color(0xFF64748B),
      ),
      hintStyle: AppTypography.inter(
        fontSize: 12.5,
        color: const Color(0xFF94A3B8),
      ),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.primary, width: 1.4),
      ),
    );
  }
}

class _ProjectDetailSheet extends ConsumerStatefulWidget {
  const _ProjectDetailSheet({required this.project});
  final Map<String, dynamic> project;

  @override
  ConsumerState<_ProjectDetailSheet> createState() =>
      _ProjectDetailSheetState();
}

class _ProjectDetailSheetState extends ConsumerState<_ProjectDetailSheet> {
  bool _loading = true;
  bool _changed = false;
  Map<String, dynamic> _detail = {};
  List<Map<String, dynamic>> _teams = [];
  List<Map<String, dynamic>> _assignments = [];

  int get _projectId => int.tryParse('${widget.project['id']}') ?? 0;

  @override
  void initState() {
    super.initState();
    _detail = Map<String, dynamic>.from(widget.project);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>('/hrm/projects/$_projectId'),
        ref.read(dioProvider).get<Object?>('/hrm/projects/$_projectId/teams'),
        ref
            .read(dioProvider)
            .get<Object?>('/hrm/projects/$_projectId/assignments'),
      ]);
      if (!mounted) return;
      setState(() {
        final d = _unwrap(res[0].data);
        if (d.isNotEmpty) _detail = d;
        _teams = _extractList(res[1].data);
        _assignments = _extractList(res[2].data);
      });
    } catch (_) {
      // Keep summary data if detail endpoint fails partially
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _allocateTeams() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _AllocateTeamSheet(
        projectId: _projectId,
        existingTeamIds: _teams
            .map((t) => int.tryParse('${t['teamId'] ?? t['id']}') ?? 0)
            .where((id) => id > 0)
            .toSet(),
      ),
    );
    if (added == true && mounted) {
      _changed = true;
      _load();
    }
  }

  Future<void> _allocateMembers() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _AllocateMemberSheet(
        projectId: _projectId,
        existingEmployeeIds: _assignments
            .map((a) => int.tryParse(
                '${a['employeeId'] ?? (a['employee'] is Map ? (a['employee'] as Map)['id'] : '')}') ?? 0)
            .where((id) => id > 0)
            .toSet(),
      ),
    );
    if (added == true && mounted) {
      _changed = true;
      _load();
    }
  }

  Future<void> _removeTeam(int teamId) async {
    try {
      await ref
          .read(dioProvider)
          .delete<Object?>('/hrm/projects/$_projectId/teams/$teamId');
      if (!mounted) return;
      _changed = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Team removed from project')),
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  Future<void> _removeAssignment(int assignmentId) async {
    try {
      await ref
          .read(dioProvider)
          .delete<Object?>('/hrm/projects/assignments/$assignmentId');
      if (!mounted) return;
      _changed = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Member removed from project')),
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (_detail['name'] ?? 'Project').toString();
    final code = (_detail['code'] ?? '').toString();
    final status = (_detail['status'] ?? 'ACTIVE').toString();
    final client = (_detail['clientName'] ?? '').toString();
    final desc = (_detail['description'] ?? '').toString();
    final progress = (_detail['progressPercent'] is num)
        ? (_detail['progressPercent'] as num).toDouble()
        : 0.0;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _changed) {
          // Caller checks return value when popped via button; PopScope handles swipe-down safely.
        }
      },
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) => SafeArea(
          top: false,
          child: ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: AppTypography.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (code.isNotEmpty) code,
                            if (client.isNotEmpty) client,
                            '${progress.round()}% complete',
                          ].join(' • '),
                          style: AppTypography.inter(
                            fontSize: 12.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusBadge(status: status),
                ],
              ),
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  desc,
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: const Color(0xFF475569),
                  ),
                ),
              ],
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              const Divider(height: 24),
              // Allocated Teams Section
              Row(
                children: [
                  Text(
                    'Allocated Teams (${_teams.length})',
                    style: AppTypography.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _allocateTeams,
                    icon: const Icon(Remix.add_line, size: 16),
                    label: const Text('Allocate Team'),
                  ),
                ],
              ),
              if (_teams.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    'No teams allocated yet.',
                    style: AppTypography.inter(
                      fontSize: 12.5,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                )
              else
                ..._teams.map((t) {
                  final teamObj = t['team'] is Map
                      ? Map<String, dynamic>.from(t['team'] as Map)
                      : t;
                  final teamId = int.tryParse('${t['teamId'] ?? teamObj['id']}') ?? 0;
                  final teamName = (teamObj['name'] ?? 'Team').toString();
                  final membersLen = teamObj['_count'] is Map
                      ? (teamObj['_count'] as Map)['members'] ?? 0
                      : (teamObj['members'] is List
                          ? (teamObj['members'] as List).length
                          : 0);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Icon(Remix.team_line,
                            size: 18, color: AppColors.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                teamName,
                                style: AppTypography.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '$membersLen members',
                                style: AppTypography.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (teamId > 0)
                          IconButton(
                            icon: const Icon(Remix.close_circle_line,
                                size: 18, color: Color(0xFFDC2626)),
                            onPressed: () => _removeTeam(teamId),
                          ),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 16),
              // Allocated Members Section
              Row(
                children: [
                  Text(
                    'Allocated Members (${_assignments.length})',
                    style: AppTypography.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _allocateMembers,
                    icon: const Icon(Remix.user_add_line, size: 16),
                    label: const Text('Allocate Member'),
                  ),
                ],
              ),
              if (_assignments.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    'No individual members allocated yet.',
                    style: AppTypography.inter(
                      fontSize: 12.5,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                )
              else
                ..._assignments.map((a) {
                  final emp = a['employee'] is Map
                      ? Map<String, dynamic>.from(a['employee'] as Map)
                      : a;
                  final assignmentId = int.tryParse('${a['id']}') ?? 0;
                  final empName = [emp['firstName'], emp['lastName']]
                      .where((x) => x != null && '$x'.isNotEmpty)
                      .join(' ');
                  final role = (a['roleName'] ?? 'Member').toString();
                  final alloc = a['allocationPercent'] ?? 100;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                              AppColors.primary.withValues(alpha: 0.12),
                          child: Text(
                            empName.isNotEmpty
                                ? empName[0].toUpperCase()
                                : 'E',
                            style: AppTypography.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                empName.isNotEmpty ? empName : 'Employee',
                                style: AppTypography.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '$role • $alloc% allocation',
                                style: AppTypography.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (assignmentId > 0)
                          IconButton(
                            icon: const Icon(Remix.close_circle_line,
                                size: 18, color: Color(0xFFDC2626)),
                            onPressed: () => _removeAssignment(assignmentId),
                          ),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(_changed),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllocateTeamSheet extends ConsumerStatefulWidget {
  const _AllocateTeamSheet({
    required this.projectId,
    required this.existingTeamIds,
  });

  final int projectId;
  final Set<int> existingTeamIds;

  @override
  ConsumerState<_AllocateTeamSheet> createState() => _AllocateTeamSheetState();
}

class _AllocateTeamSheetState extends ConsumerState<_AllocateTeamSheet> {
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<Map<String, dynamic>> _teams = [];
  final Set<int> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(dioProvider)
          .get<Object?>('/hrm/projects/resources/available-teams');
      if (!mounted) return;
      setState(() => _teams = _extractList(res.data));
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_selected.isEmpty) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).post<Object?>(
        '/hrm/projects/${widget.projectId}/teams',
        data: {'teamIds': _selected.toList()},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = _teams.where((t) {
      final id = int.tryParse('${t['id']}') ?? 0;
      return id > 0 && !widget.existingTeamIds.contains(id);
    }).toList();

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Allocate Teams',
              style: AppTypography.inter(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Select teams to assign to this project',
              style: AppTypography.inter(
                fontSize: 12.5,
                color: const Color(0xFF64748B),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: AppTypography.inter(
                  fontSize: 12.5,
                  color: const Color(0xFFDC2626),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (available.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No more available teams to allocate.',
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: const Color(0xFF64748B),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: available.length,
                  itemBuilder: (_, idx) {
                    final t = available[idx];
                    final id = int.tryParse('${t['id']}') ?? 0;
                    final checked = _selected.contains(id);
                    final membersCount = t['_count'] is Map
                        ? (t['_count'] as Map)['members'] ?? 0
                        : 0;
                    return CheckboxListTile(
                      value: checked,
                      activeColor: AppColors.primary,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${t['name'] ?? 'Team'}',
                        style: AppTypography.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '$membersCount members',
                        style: AppTypography.inter(
                          fontSize: 12,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selected.add(id);
                          } else {
                            _selected.remove(id);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed:
                    (_submitting || _selected.isEmpty) ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Allocate Selected (${_selected.length})',
                        style: AppTypography.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllocateMemberSheet extends ConsumerStatefulWidget {
  const _AllocateMemberSheet({
    required this.projectId,
    required this.existingEmployeeIds,
  });

  final int projectId;
  final Set<int> existingEmployeeIds;

  @override
  ConsumerState<_AllocateMemberSheet> createState() =>
      _AllocateMemberSheetState();
}

class _AllocateMemberSheetState extends ConsumerState<_AllocateMemberSheet> {
  final _searchCtrl = TextEditingController();
  final _roleCtrl = TextEditingController(text: 'Developer');
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<Map<String, dynamic>> _employees = [];
  final Set<int> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _roleCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(dioProvider)
          .get<Object?>('/hrm/projects/resources/available-employees');
      if (!mounted) return;
      setState(() => _employees = _extractList(res.data));
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_selected.isEmpty) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).post<Object?>(
        '/hrm/projects/${widget.projectId}/assignments/bulk',
        data: {
          'employeeIds': _selected.toList(),
          if (_roleCtrl.text.trim().isNotEmpty)
            'roleName': _roleCtrl.text.trim(),
          'allocationPercent': 100,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final available = _employees.where((e) {
      final id = int.tryParse('${e['id']}') ?? 0;
      if (id <= 0 || widget.existingEmployeeIds.contains(id)) return false;
      if (q.isEmpty) return true;
      final name = [e['firstName'], e['lastName']]
          .where((x) => x != null)
          .join(' ')
          .toLowerCase();
      final code = (e['employeeCode'] ?? '').toString().toLowerCase();
      return name.contains(q) || code.contains(q);
    }).toList();

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Allocate Members',
              style: AppTypography.inter(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search available employees...',
                prefixIcon: const Icon(Remix.search_line, size: 18),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _roleCtrl,
              decoration: InputDecoration(
                labelText: 'Project Role (e.g. Developer, QA)',
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: AppTypography.inter(
                  fontSize: 12.5,
                  color: const Color(0xFFDC2626),
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (available.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No matching available employees.',
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: const Color(0xFF64748B),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: available.length,
                  itemBuilder: (_, idx) {
                    final e = available[idx];
                    final id = int.tryParse('${e['id']}') ?? 0;
                    final checked = _selected.contains(id);
                    final name = [e['firstName'], e['lastName']]
                        .where((x) => x != null && '$x'.isNotEmpty)
                        .join(' ');
                    final desig = e['designation'] is Map
                        ? (e['designation'] as Map)['name']?.toString()
                        : null;
                    return CheckboxListTile(
                      value: checked,
                      activeColor: AppColors.primary,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        name.isNotEmpty ? name : '${e['email'] ?? 'Employee'}',
                        style: AppTypography.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        [e['employeeCode'], desig]
                            .where((x) => x != null && '$x'.isNotEmpty)
                            .join(' • '),
                        style: AppTypography.inter(
                          fontSize: 11.5,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selected.add(id);
                          } else {
                            _selected.remove(id);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed:
                    (_submitting || _selected.isEmpty) ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Allocate Members (${_selected.length})',
                        style: AppTypography.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. CRM & LEADS + CUSTOMERS SCREEN (GET /leads, GET /customers)
// ---------------------------------------------------------------------------
class CrmLeadsModuleView extends ConsumerStatefulWidget {
  const CrmLeadsModuleView({super.key});
  @override
  ConsumerState<CrmLeadsModuleView> createState() => _CrmLeadsModuleViewState();
}

class _CrmLeadsModuleViewState extends ConsumerState<CrmLeadsModuleView> {
  final _searchCtrl = TextEditingController();
  int _tab = 0; // 0 = Leads, 1 = Customers
  bool _loading = true;
  String? _error;
  String _leadStatus = 'ALL';
  String _customerStatus = 'ALL';
  String _customerCity = 'ALL';
  String _customerSortBy = 'NAME_ASC';
  List<Map<String, dynamic>> _leads = [];
  List<Map<String, dynamic>> _customers = [];

  int get _activeCustomerFilters {
    int c = 0;
    if (_customerStatus != 'ALL') c++;
    if (_customerCity != 'ALL') c++;
    if (_customerSortBy != 'NAME_ASC') c++;
    return c;
  }

  void _resetCustomerFilters() {
    final statusChanged = _customerStatus != 'ALL';
    setState(() {
      _customerStatus = 'ALL';
      _customerCity = 'ALL';
      _customerSortBy = 'NAME_ASC';
    });
    if (statusChanged) _load();
  }

  Future<void> _openCustomerFilterSheet(List<String> cities) async {
    final result = await showModalBottomSheet<_CustomerFilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _CustomerFilterSheet(
        initialStatus: _customerStatus,
        initialCity: _customerCity,
        initialSortBy: _customerSortBy,
        cities: cities,
      ),
    );
    if (result == null || !mounted) return;
    final statusChanged = result.status != _customerStatus;
    setState(() {
      _customerStatus = result.status;
      _customerCity = result.city;
      _customerSortBy = result.sortBy;
    });
    if (statusChanged) _load();
  }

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = _searchCtrl.text.trim();
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>(
          '/leads',
          queryParameters: {
            'page': 1,
            'limit': 100,
            if (_leadStatus != 'ALL') 'status': _leadStatus,
            if (q.isNotEmpty) 'search': q,
          },
        ),
        ref.read(dioProvider).get<Object?>(
          '/customers',
          queryParameters: {
            'page': 1,
            'limit': 100,
            if (_customerStatus != 'ALL') 'status': _customerStatus,
            if (q.isNotEmpty) 'search': q,
          },
        ).catchError(
          (_) => Response<Object?>(
            requestOptions: RequestOptions(path: '/customers'),
            data: const [],
          ),
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _leads = _extractList(res[0].data);
        _customers = _extractList(res[1].data);
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openLeadDetail(Map<String, dynamic> l, NumberFormat currency) {
    final fullName = [l['firstName'], l['lastName']]
        .where((x) => x != null && '$x'.isNotEmpty)
        .join(' ');
    final title = fullName.isNotEmpty ? fullName : '${l['title'] ?? 'Lead'}';
    final val = l['value'] is num ? (l['value'] as num).toDouble() : 0.0;
    _showCrmDetailSheet(
      title: title,
      subtitle: '${l['companyName'] ?? l['source'] ?? 'CRM Lead'}',
      status: '${l['status'] ?? 'NEW'}',
      rows: [
        ('Company', '${l['companyName'] ?? '—'}'),
        ('Phone', '${l['phone'] ?? '—'}'),
        ('Email', '${l['email'] ?? '—'}'),
        ('Source', '${l['source'] ?? '—'}'),
        ('Deal Value', currency.format(val)),
        ('Status', '${l['status'] ?? 'NEW'}'),
      ],
    );
  }

  void _openCustomerDetail(Map<String, dynamic> c) {
    final fullName = [c['firstName'], c['lastName']]
        .where((x) => x != null && '$x'.isNotEmpty)
        .join(' ');
    final title = fullName.isNotEmpty
        ? fullName
        : '${c['name'] ?? c['companyName'] ?? 'Customer'}';
    final st = (c['status'] ??
            (c['isActive'] == false ? 'INACTIVE' : 'ACTIVE'))
        .toString();
    _showCrmDetailSheet(
      title: title,
      subtitle: '${c['companyName'] ?? c['company'] ?? 'Customer'}',
      status: st,
      rows: [
        ('Company', '${c['companyName'] ?? c['company'] ?? '—'}'),
        ('Phone', '${c['phone'] ?? c['mobile'] ?? '—'}'),
        ('Email', '${c['email'] ?? '—'}'),
        ('City', '${c['city'] ?? '—'}'),
        ('Source / Stage', '${c['stage'] ?? c['source'] ?? '—'}'),
        ('Status', st),
      ],
    );
  }

  void _showCrmDetailSheet({
    required String title,
    required String subtitle,
    required String status,
    required List<(String, String)> rows,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    child: Text(
                      title.isNotEmpty ? title[0].toUpperCase() : 'C',
                      style: AppTypography.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppTypography.inter(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: AppTypography.inter(
                            fontSize: 12.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusBadge(status: status),
                ],
              ),
              const Divider(height: 24),
              ...rows.map((r) => _DetailRow(label: r.$1, value: r.$2)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency =
        NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

    int newLeads = 0;
    int qualifiedLeads = 0;
    int wonLeads = 0;
    for (final l in _leads) {
      final st = (l['status'] ?? '').toString().toUpperCase();
      if (st == 'NEW') newLeads++;
      if (st == 'QUALIFIED') qualifiedLeads++;
      if (st == 'WON') wonLeads++;
    }

    int activeCustomers = 0;
    int inactiveCustomers = 0;
    final customerCities = <String>{'ALL'};
    for (final c in _customers) {
      final st = (c['status'] ??
              (c['isActive'] == false ? 'INACTIVE' : 'ACTIVE'))
          .toString()
          .toUpperCase();
      if (st == 'ACTIVE') {
        activeCustomers++;
      } else {
        inactiveCustomers++;
      }
      final city = (c['city'] ?? '').toString().trim();
      if (city.isNotEmpty) customerCities.add(city);
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final visibleLeads = _leads.where((l) {
      final st = (l['status'] ?? '').toString().toUpperCase();
      if (_leadStatus != 'ALL' && st != _leadStatus) return false;
      if (q.isEmpty) return true;
      final fullName = [l['firstName'], l['lastName']]
          .where((x) => x != null)
          .join(' ')
          .toLowerCase();
      final company = (l['companyName'] ?? '').toString().toLowerCase();
      final phone = (l['phone'] ?? '').toString().toLowerCase();
      final email = (l['email'] ?? '').toString().toLowerCase();
      return fullName.contains(q) ||
          company.contains(q) ||
          phone.contains(q) ||
          email.contains(q);
    }).toList();

    final visibleCustomers = _customers.where((c) {
      final st = (c['status'] ??
              (c['isActive'] == false ? 'INACTIVE' : 'ACTIVE'))
          .toString()
          .toUpperCase();
      if (_customerStatus != 'ALL' && st != _customerStatus) return false;
      if (_customerCity != 'ALL') {
        final city = (c['city'] ?? '').toString().trim();
        if (city != _customerCity) return false;
      }
      if (q.isEmpty) return true;
      final fullName = [c['firstName'], c['lastName'], c['name']]
          .where((x) => x != null)
          .join(' ')
          .toLowerCase();
      final company =
          (c['companyName'] ?? c['company'] ?? '').toString().toLowerCase();
      final phone = (c['phone'] ?? c['mobile'] ?? '').toString().toLowerCase();
      final email = (c['email'] ?? '').toString().toLowerCase();
      return fullName.contains(q) ||
          company.contains(q) ||
          phone.contains(q) ||
          email.contains(q);
    }).toList();

    visibleCustomers.sort((a, b) {
      String nameOf(Map<String, dynamic> m) =>
          [m['firstName'], m['lastName'], m['name']]
              .where((x) => x != null && '$x'.isNotEmpty)
              .join(' ')
              .toLowerCase();
      switch (_customerSortBy) {
        case 'NAME_DESC':
          return nameOf(b).compareTo(nameOf(a));
        case 'NEWEST':
          return (b['createdAt'] ?? '')
              .toString()
              .compareTo((a['createdAt'] ?? '').toString());
        case 'NAME_ASC':
        default:
          return nameOf(a).compareTo(nameOf(b));
      }
    });

    final cityList = customerCities.toList();
    final activeCustFilters = _activeCustomerFilters;

    final isLeads = _tab == 0;
    final activeItems = isLeads ? visibleLeads : visibleCustomers;

    return Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Leads / Customers Segmented Switcher
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _crmTabSegment(
                      label: 'Leads (${_leads.length})',
                      icon: Remix.user_star_line,
                      selected: isLeads,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    _crmTabSegment(
                      label: 'Customers (${_customers.length})',
                      icon: Remix.building_2_line,
                      selected: !isLeads,
                      onTap: () => setState(() => _tab = 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Summary Strip
              if (isLeads)
                Row(
                  children: [
                    _EmpStatPill(
                      label: 'Total',
                      count: _leads.length,
                      color: AppColors.textPrimary,
                      bg: const Color(0xFFF1F5F9),
                      selected: _leadStatus == 'ALL',
                      onTap: () {
                        setState(() => _leadStatus = 'ALL');
                        _load();
                      },
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'New',
                      count: newLeads,
                      color: const Color(0xFF1D4ED8),
                      bg: const Color(0xFFDBEAFE),
                      selected: _leadStatus == 'NEW',
                      onTap: () {
                        setState(() => _leadStatus = 'NEW');
                        _load();
                      },
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Qualified',
                      count: qualifiedLeads,
                      color: const Color(0xFFB45309),
                      bg: const Color(0xFFFEF3C7),
                      selected: _leadStatus == 'QUALIFIED',
                      onTap: () {
                        setState(() => _leadStatus = 'QUALIFIED');
                        _load();
                      },
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Won',
                      count: wonLeads,
                      color: const Color(0xFF166534),
                      bg: const Color(0xFFDCFCE7),
                      selected: _leadStatus == 'WON',
                      onTap: () {
                        setState(() => _leadStatus = 'WON');
                        _load();
                      },
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    _EmpStatPill(
                      label: 'Total',
                      count: _customers.length,
                      color: AppColors.textPrimary,
                      bg: const Color(0xFFF1F5F9),
                      selected: _customerStatus == 'ALL',
                      onTap: () {
                        setState(() => _customerStatus = 'ALL');
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _EmpStatPill(
                      label: 'Active',
                      count: activeCustomers,
                      color: const Color(0xFF166534),
                      bg: const Color(0xFFDCFCE7),
                      selected: _customerStatus == 'ACTIVE',
                      onTap: () {
                        setState(() => _customerStatus = 'ACTIVE');
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _EmpStatPill(
                      label: 'Inactive',
                      count: inactiveCustomers,
                      color: const Color(0xFF991B1B),
                      bg: const Color(0xFFFEE2E2),
                      selected: _customerStatus == 'INACTIVE',
                      onTap: () {
                        setState(() => _customerStatus = 'INACTIVE');
                        _load();
                      },
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              // Search + Filter Row
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _searchCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _load(),
                        onChanged: (_) => setState(() {}),
                        style: AppTypography.inter(
                          fontSize: 13.5,
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: isLeads
                              ? 'Search leads by name, company, or phone...'
                              : 'Search customers by name, company, or email...',
                          hintStyle: AppTypography.inter(
                            fontSize: 13,
                            color: const Color(0xFF94A3B8),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          prefixIcon: const Icon(
                            Remix.search_line,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Remix.close_circle_fill,
                                    size: 18,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    _load();
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.primary.withValues(alpha: 0.6),
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!isLeads) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _openCustomerFilterSheet(cityList),
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: activeCustFilters > 0
                              ? AppColors.primary.withValues(alpha: 0.1)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: activeCustFilters > 0
                                ? AppColors.primary.withValues(alpha: 0.4)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Remix.equalizer_line,
                              size: 18,
                              color: activeCustFilters > 0
                                  ? AppColors.primary
                                  : const Color(0xFF475569),
                            ),
                            if (activeCustFilters > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$activeCustFilters',
                                  style: AppTypography.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (isLeads) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'ALL',
                      'NEW',
                      'CONTACTED',
                      'QUALIFIED',
                      'WON',
                      'LOST',
                    ].map((st) {
                      final selected = _leadStatus == st;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            setState(() => _leadStatus = st);
                            _load();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: selected
                                    ? AppColors.primary
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              st == 'ALL' ? 'All' : st,
                              style: AppTypography.inter(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ] else ...[
                if (activeCustFilters > 0 || q.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Showing ${visibleCustomers.length} of ${_customers.length}',
                        style: AppTypography.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const Spacer(),
                      if (activeCustFilters > 0)
                        GestureDetector(
                          onTap: _resetCustomerFilters,
                          child: Text(
                            'Reset filters',
                            style: AppTypography.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AppErrorWidget(message: _error!, onRetry: _load)
                  : activeItems.isEmpty
                      ? AppEmptyState(
                          title: isLeads
                              ? 'No CRM leads found'
                              : 'No customers found',
                          message: 'Try adjusting your search or filter.',
                        )
                      : RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: activeItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              if (isLeads) {
                                final l = visibleLeads[idx];
                                final fullName = [l['firstName'], l['lastName']]
                                    .where((x) => x != null && '$x'.isNotEmpty)
                                    .join(' ');
                                final title = fullName.isNotEmpty
                                    ? fullName
                                    : '${l['title'] ?? 'Lead'}';
                                final val = l['value'] is num
                                    ? (l['value'] as num).toDouble()
                                    : 0.0;
                                final company =
                                    (l['companyName'] ?? l['source'] ?? 'CRM')
                                        .toString();
                                final contact =
                                    (l['phone'] ?? l['email'] ?? '').toString();
                                return _crmCard(
                                  title: title,
                                  subtitle: company,
                                  contact: contact,
                                  status: '${l['status'] ?? 'NEW'}',
                                  trailingValue:
                                      val > 0 ? currency.format(val) : null,
                                  onTap: () => _openLeadDetail(l, currency),
                                );
                              } else {
                                final c = visibleCustomers[idx];
                                final fullName = [c['firstName'], c['lastName']]
                                    .where((x) => x != null && '$x'.isNotEmpty)
                                    .join(' ');
                                final title = fullName.isNotEmpty
                                    ? fullName
                                    : '${c['name'] ?? c['companyName'] ?? 'Customer'}';
                                final company = (c['companyName'] ??
                                        c['company'] ??
                                        c['city'] ??
                                        'Customer')
                                    .toString();
                                final contact = (c['phone'] ??
                                        c['mobile'] ??
                                        c['email'] ??
                                        '')
                                    .toString();
                                final st = (c['status'] ??
                                        (c['isActive'] == false
                                            ? 'INACTIVE'
                                            : 'ACTIVE'))
                                    .toString();
                                return _crmCard(
                                  title: title,
                                  subtitle: company,
                                  contact: contact,
                                  status: st,
                                  onTap: () => _openCustomerDetail(c),
                                );
                              }
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _crmTabSegment({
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
              Text(
                label,
                style: AppTypography.inter(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? AppColors.primary : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _crmCard({
    required String title,
    required String subtitle,
    required String contact,
    required String status,
    String? trailingValue,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  title.isNotEmpty ? title[0].toUpperCase() : 'C',
                  style: AppTypography.inter(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    if (contact.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Remix.phone_line,
                            size: 12.5,
                            color: Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              contact,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.inter(
                                fontSize: 11.5,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _StatusBadge(status: status),
                  if (trailingValue != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      trailingValue,
                      style: AppTypography.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerFilterResult {
  const _CustomerFilterResult({
    required this.status,
    required this.city,
    required this.sortBy,
  });

  final String status;
  final String city;
  final String sortBy;
}

class _CustomerFilterSheet extends StatefulWidget {
  const _CustomerFilterSheet({
    required this.initialStatus,
    required this.initialCity,
    required this.initialSortBy,
    required this.cities,
  });

  final String initialStatus;
  final String initialCity;
  final String initialSortBy;
  final List<String> cities;

  @override
  State<_CustomerFilterSheet> createState() => _CustomerFilterSheetState();
}

class _CustomerFilterSheetState extends State<_CustomerFilterSheet> {
  late String _status = widget.initialStatus;
  late String _city = widget.initialCity;
  late String _sortBy = widget.initialSortBy;

  static const _sortOptions = [
    ('NAME_ASC', 'Name (A–Z)'),
    ('NAME_DESC', 'Name (Z–A)'),
    ('NEWEST', 'Newest Added'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Filter & Sort Customers',
                    style: AppTypography.inter(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _status = 'ALL';
                        _city = 'ALL';
                        _sortBy = 'NAME_ASC';
                      });
                    },
                    child: Text(
                      'Reset',
                      style: AppTypography.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _sectionTitle('Status'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    ('ALL', 'All'),
                    ('ACTIVE', 'Active'),
                    ('INACTIVE', 'Inactive'),
                  ].map((item) {
                    final selected = _status == item.$1;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _status = item.$1),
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
                          child: Center(
                            child: Text(
                              item.$2,
                              style: AppTypography.inter(
                                fontSize: 12.5,
                                fontWeight:
                                    selected ? FontWeight.w700 : FontWeight.w600,
                                color: selected
                                    ? AppColors.primary
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (widget.cities.length > 1) ...[
                const SizedBox(height: 16),
                _sectionTitle('City'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.cities.map((c) {
                    return _pill(
                      label: c == 'ALL' ? 'All Cities' : c,
                      selected: _city == c,
                      onTap: () => setState(() => _city = c),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 16),
              _sectionTitle('Sort By'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _sortOptions.map((opt) {
                  return _pill(
                    label: opt.$2,
                    selected: _sortBy == opt.$1,
                    onTap: () => setState(() => _sortBy = opt.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop(
                      _CustomerFilterResult(
                        status: _status,
                        city: _city,
                        sortBy: _sortBy,
                      ),
                    );
                  },
                  child: Text(
                    'Apply Filters',
                    style: AppTypography.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Text(
        title,
        style: AppTypography.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF475569),
        ),
      );

  Widget _pill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.1)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.inter(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. REPORTS SCREEN (GET /reports/summary + /hrm/projects/reports)
// ---------------------------------------------------------------------------
class ReportsModuleView extends ConsumerStatefulWidget {
  const ReportsModuleView({super.key});
  @override
  ConsumerState<ReportsModuleView> createState() => _ReportsModuleViewState();
}

class _ReportsModuleViewState extends ConsumerState<ReportsModuleView> {
  bool _loading = true;
  String? _error;
  String _category = 'ALL';
  Map<String, dynamic> _data = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>('/reports/summary').catchError(
              (_) => Response<Object?>(
                requestOptions: RequestOptions(path: '/reports/summary'),
                data: null,
              ),
            ),
        ref.read(dioProvider).get<Object?>('/hrm/projects/reports').catchError(
              (_) => Response<Object?>(
                requestOptions: RequestOptions(path: '/hrm/projects/reports'),
                data: null,
              ),
            ),
        ref
            .read(dioProvider)
            .get<Object?>('/admin/hrms/live-dashboard')
            .catchError(
              (_) => Response<Object?>(
                requestOptions:
                    RequestOptions(path: '/admin/hrms/live-dashboard'),
                data: null,
              ),
            ),
      ]);
      if (!mounted) return;
      final rep = _unwrap(res[0].data);
      final projRep = _unwrap(res[1].data);
      final liveHrms = _unwrap(res[2].data);
      setState(() => _data = {
            ...rep,
            ...projRep,
            if (liveHrms.isNotEmpty) 'liveHrms': liveHrms,
          });
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _sumCounts(List<Map<String, dynamic>> items) {
    int sum = 0;
    for (final item in items) {
      final c = item['count'];
      if (c is num) sum += c.toInt();
    }
    return sum;
  }

  Color _statusColor(String status) {
    final s = status.toUpperCase();
    if (s.contains('COMPLET') || s.contains('PRESENT') || s == 'WON') {
      return const Color(0xFF16A34A);
    }
    if (s.contains('PROGRESS') || s.contains('ACTIVE')) {
      return AppColors.primary;
    }
    if (s.contains('PEND') || s.contains('LATE') || s.contains('LEAVE')) {
      return const Color(0xFFD97706);
    }
    if (s.contains('OVERDUE') || s.contains('ABSENT') || s.contains('BLOCK')) {
      return const Color(0xFFDC2626);
    }
    return const Color(0xFF64748B);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return AppErrorWidget(message: _error!, onRetry: _load);

    final tasks = _extractList(_data['taskCompletion']);
    final teams = _extractList(_data['teamPerformance']);
    final workload = _extractList(_data['employeeWorkload']);

    final attMap = _data['attendance'] is Map
        ? Map<String, dynamic>.from(_data['attendance'] as Map)
        : (_data['liveHrms'] is Map &&
                (_data['liveHrms'] as Map)['summary'] is Map)
            ? Map<String, dynamic>.from(
                (_data['liveHrms'] as Map)['summary'] as Map,
              )
            : const <String, dynamic>{};

    int attInt(String k) {
      final v = attMap[k];
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? 0;
    }

    final List<Map<String, dynamic>> attendance =
        _extractList(_data['attendanceSummary']).isNotEmpty
            ? _extractList(_data['attendanceSummary'])
            : attMap.isNotEmpty
                ? [
                    {'status': 'PRESENT', 'count': attInt('present')},
                    {'status': 'LATE', 'count': attInt('late')},
                    {'status': 'HALF_DAY', 'count': attInt('halfDay')},
                    {'status': 'ABSENT', 'count': attInt('absent')},
                    {'status': 'ON_LEAVE', 'count': attInt('onLeave')},
                  ]
                : const [];

    final totalTasks = _sumCounts(tasks);
    final totalAttendance = attInt('totalRecords') > 0
        ? attInt('totalRecords')
        : _sumCounts(attendance);
    final presentRate = attMap['presentRate']?.toString();
    final avgHours = attMap['avgWorkingHours']?.toString();

    final showTasks = _category == 'ALL' || _category == 'TASKS';
    final showTeams = _category == 'ALL' || _category == 'TEAMS';
    final showWorkload = _category == 'ALL' || _category == 'WORKLOAD';
    final showAttendance = _category == 'ALL' || _category == 'ATTENDANCE';

    return Column(
      children: [
        // Category Filter Header
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ('ALL', 'All Reports', Remix.bar_chart_box_line),
                ('TASKS', 'Tasks', Remix.task_line),
                ('TEAMS', 'Teams', Remix.team_line),
                ('WORKLOAD', 'Workload', Remix.user_settings_line),
                ('ATTENDANCE', 'Attendance', Remix.calendar_check_line),
              ].map((cat) {
                final selected = _category == cat.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() => _category = cat.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected
                              ? AppColors.primary
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            cat.$3,
                            size: 14,
                            color: selected
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            cat.$2,
                            style: AppTypography.inter(
                              fontSize: 12,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Executive KPI Grid
                Row(
                  children: [
                    _ReportKpiCard(
                      label: 'Total Tasks',
                      value: '$totalTasks',
                      icon: Remix.task_line,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 10),
                    _ReportKpiCard(
                      label: 'Teams',
                      value: '${teams.length}',
                      icon: Remix.team_line,
                      color: const Color(0xFF0284C7),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _ReportKpiCard(
                      label: 'Tracked Staff',
                      value: '${workload.length}',
                      icon: Remix.user_star_line,
                      color: const Color(0xFF7C3AED),
                    ),
                    const SizedBox(width: 10),
                    _ReportKpiCard(
                      label: 'Attendance Logs',
                      value: '$totalAttendance',
                      icon: Remix.calendar_check_line,
                      color: const Color(0xFF16A34A),
                    ),
                  ],
                ),
                if (showTasks) ...[
                  const SizedBox(height: 14),
                  _ReportCard(
                    title: 'Task Completion Breakdown',
                    icon: Remix.pie_chart_2_line,
                    emptyText: 'No task completion records available.',
                    isEmpty: tasks.isEmpty,
                    child: Column(
                      children: tasks.map((r) {
                        final status = '${r['status'] ?? '—'}';
                        final count =
                            (r['count'] is num) ? (r['count'] as num).toInt() : 0;
                        final pct =
                            totalTasks > 0 ? (count / totalTasks) : 0.0;
                        final color = _statusColor(status);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      status,
                                      style: AppTypography.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '$count (${(pct * 100).round()}%)',
                                    style: AppTypography.inter(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              LinearProgressIndicator(
                                value: pct.clamp(0.0, 1.0),
                                backgroundColor: const Color(0xFFF1F5F9),
                                color: color,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
                if (showTeams) ...[
                  const SizedBox(height: 14),
                  _ReportCard(
                    title: 'Team Performance',
                    icon: Remix.team_line,
                    emptyText: 'No team performance records available.',
                    isEmpty: teams.isEmpty,
                    child: Column(
                      children: teams.map((t) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Remix.team_line,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${t['name'] ?? 'Team'}',
                                      style: AppTypography.inter(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      'Lead: ${t['leaderName'] ?? '—'}',
                                      style: AppTypography.inter(
                                        fontSize: 11.5,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${t['memberCount'] ?? 0} members',
                                    style: AppTypography.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  Text(
                                    '${t['projectCount'] ?? 0} projects',
                                    style: AppTypography.inter(
                                      fontSize: 11.5,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
                if (showWorkload) ...[
                  const SizedBox(height: 14),
                  _ReportCard(
                    title: 'Employee Workload',
                    icon: Remix.user_settings_line,
                    emptyText: 'No employee workload records available.',
                    isEmpty: workload.isEmpty,
                    child: Column(
                      children: workload.map((e) {
                        final empName = '${e['name'] ?? 'Employee'}';
                        final alloc = (e['allocationPercent'] is num)
                            ? (e['allocationPercent'] as num).toDouble()
                            : 0.0;
                        final taskCount = e['taskCount'] ?? 0;
                        final barColor = alloc > 100
                            ? const Color(0xFFDC2626)
                            : alloc >= 80
                                ? const Color(0xFFD97706)
                                : const Color(0xFF16A34A);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor:
                                        AppColors.primary.withValues(alpha: 0.1),
                                    child: Text(
                                      empName.isNotEmpty
                                          ? empName[0].toUpperCase()
                                          : 'E',
                                      style: AppTypography.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      empName,
                                      style: AppTypography.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${alloc.round()}% • $taskCount tasks',
                                    style: AppTypography.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: barColor,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              LinearProgressIndicator(
                                value: (alloc / 100).clamp(0.0, 1.0),
                                backgroundColor: const Color(0xFFF1F5F9),
                                color: barColor,
                                minHeight: 5,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
                if (showAttendance) ...[
                  const SizedBox(height: 14),
                  _ReportCard(
                    title: 'Attendance Summary',
                    icon: Remix.calendar_check_line,
                    emptyText: 'No attendance summary records available.',
                    isEmpty: attendance.isEmpty,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (presentRate != null || avgHours != null) ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (presentRate != null)
                                _ProjectMetaChip(
                                  icon: Remix.pie_chart_line,
                                  label: 'Present Rate: $presentRate',
                                ),
                              if (avgHours != null)
                                _ProjectMetaChip(
                                  icon: Remix.time_line,
                                  label: 'Avg Hours: $avgHours',
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        ...attendance.map((a) {
                        final status = '${a['status'] ?? '—'}';
                        final count =
                            (a['count'] is num) ? (a['count'] as num).toInt() : 0;
                        final pct = totalAttendance > 0
                            ? (count / totalAttendance)
                            : 0.0;
                        final color = _statusColor(status);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      status,
                                      style: AppTypography.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '$count (${(pct * 100).round()}%)',
                                    style: AppTypography.inter(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              LinearProgressIndicator(
                                value: pct.clamp(0.0, 1.0),
                                backgroundColor: const Color(0xFFF1F5F9),
                                color: color,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ],
                          ),
                        );
                      }),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportKpiCard extends StatelessWidget {
  const _ReportKpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: AppTypography.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    label,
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
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.icon,
    required this.isEmpty,
    required this.emptyText,
    required this.child,
  });

  final String title;
  final IconData icon;
  final bool isEmpty;
  final String emptyText;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: AppTypography.inter(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isEmpty)
            Text(
              emptyText,
              style: AppTypography.inter(
                fontSize: 12.5,
                color: const Color(0xFF64748B),
              ),
            )
          else
            child,
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final up = status.toUpperCase();
    final isGood = ['ACTIVE', 'APPROVED', 'COMPLETED', 'WON', 'PRESENT']
        .contains(up);
    final isBad = ['INACTIVE', 'REJECTED', 'LOST', 'ABSENT'].contains(up);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isGood
            ? const Color(0xFFDCFCE7)
            : isBad
                ? const Color(0xFFFEE2E2)
                : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        up,
        style: AppTypography.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: isGood
              ? const Color(0xFF166534)
              : isBad
                  ? const Color(0xFF991B1B)
                  : const Color(0xFF475569),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: AppTypography.inter(
                  fontSize: 12.5, color: const Color(0xFF64748B)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.inter(
                  fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. USERS & ROLES SCREEN (GET /employees?excludeAdmins=false + GET /auth/roles)
// ---------------------------------------------------------------------------
class UsersRolesModuleView extends ConsumerStatefulWidget {
  const UsersRolesModuleView({super.key});
  @override
  ConsumerState<UsersRolesModuleView> createState() =>
      _UsersRolesModuleViewState();
}

class _UsersRolesModuleViewState extends ConsumerState<UsersRolesModuleView> {
  final _searchCtrl = TextEditingController();
  int _tab = 0; // 0 = Users, 1 = Roles
  bool _loading = true;
  String? _error;
  String _userStatus = 'ALL';
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _roles = [];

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        ref.read(dioProvider).get<Object?>(
          '/employees',
          queryParameters: {
            'page': 1,
            'limit': 100,
            'excludeAdmins': 'false',
          },
        ),
        ref.read(dioProvider).get<Object?>('/auth/roles').catchError(
              (_) => Response<Object?>(
                requestOptions: RequestOptions(path: '/auth/roles'),
                data: const [],
              ),
            ),
      ]);
      if (!mounted) return;
      setState(() {
        _users = _extractList(res[0].data);
        _roles = _extractList(res[1].data);
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openRoleDetail(Map<String, dynamic> role) {
    final roleId = role['id'];
    final roleName = (role['name'] ?? role['type'] ?? 'Role').toString();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: FutureBuilder<Response<Object?>>(
            future: roleId != null
                ? ref
                    .read(dioProvider)
                    .get<Object?>('/auth/roles/$roleId/permissions')
                : Future.value(
                    Response<Object?>(
                      requestOptions:
                          RequestOptions(path: '/auth/roles/permissions'),
                      data: const [],
                    ),
                  ),
            builder: (ctx, snap) {
              final perms = snap.hasData
                  ? _extractList(snap.data!.data)
                  : _extractList(role['permissions']);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          roleName,
                          style: AppTypography.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _StatusBadge(status: '${role['type'] ?? 'ROLE'}'),
                    ],
                  ),
                  if ((role['description'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${role['description']}',
                      style: AppTypography.inter(
                        fontSize: 12.5,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                  const Divider(height: 22),
                  Text(
                    'Permissions (${perms.length})',
                    style: AppTypography.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (snap.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator(minHeight: 2)
                  else if (perms.isEmpty)
                    Text(
                      'No explicit permissions listed.',
                      style: AppTypography.inter(
                        fontSize: 12.5,
                        color: const Color(0xFF64748B),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: perms.map((p) {
                            final code = (p['code'] ??
                                    '${p['module'] ?? ''}:${p['action'] ?? ''}')
                                .toString();
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                code,
                                style: AppTypography.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF334155),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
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

  @override
  Widget build(BuildContext context) {
    int activeUsers = 0;
    int inactiveUsers = 0;
    for (final u in _users) {
      final st = (u['status'] ?? 'ACTIVE').toString().toUpperCase();
      if (st == 'ACTIVE') {
        activeUsers++;
      } else {
        inactiveUsers++;
      }
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final visibleUsers = _users.where((u) {
      final st = (u['status'] ?? 'ACTIVE').toString().toUpperCase();
      if (_userStatus != 'ALL' && st != _userStatus) return false;
      if (q.isEmpty) return true;
      final name = [u['firstName'], u['lastName']]
          .where((x) => x != null)
          .join(' ')
          .toLowerCase();
      final email = (u['email'] ?? '').toString().toLowerCase();
      final code = (u['employeeCode'] ?? '').toString().toLowerCase();
      return name.contains(q) || email.contains(q) || code.contains(q);
    }).toList();

    final visibleRoles = _roles.where((r) {
      if (q.isEmpty) return true;
      final name = (r['name'] ?? '').toString().toLowerCase();
      final type = (r['type'] ?? '').toString().toLowerCase();
      return name.contains(q) || type.contains(q);
    }).toList();

    final isUsers = _tab == 0;
    final activeList = isUsers ? visibleUsers : visibleRoles;

    return Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _segBtn(
                      label: 'Users (${_users.length})',
                      icon: Remix.user_line,
                      selected: isUsers,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    _segBtn(
                      label: 'Roles (${_roles.length})',
                      icon: Remix.shield_user_line,
                      selected: !isUsers,
                      onTap: () => setState(() => _tab = 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (isUsers) ...[
                Row(
                  children: [
                    _EmpStatPill(
                      label: 'Total',
                      count: _users.length,
                      color: AppColors.textPrimary,
                      bg: const Color(0xFFF1F5F9),
                      selected: _userStatus == 'ALL',
                      onTap: () => setState(() => _userStatus = 'ALL'),
                    ),
                    const SizedBox(width: 8),
                    _EmpStatPill(
                      label: 'Active',
                      count: activeUsers,
                      color: const Color(0xFF166534),
                      bg: const Color(0xFFDCFCE7),
                      selected: _userStatus == 'ACTIVE',
                      onTap: () => setState(() => _userStatus = 'ACTIVE'),
                    ),
                    const SizedBox(width: 8),
                    _EmpStatPill(
                      label: 'Inactive',
                      count: inactiveUsers,
                      color: const Color(0xFF991B1B),
                      bg: const Color(0xFFFEE2E2),
                      selected: _userStatus == 'INACTIVE',
                      onTap: () => setState(() => _userStatus = 'INACTIVE'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                height: 44,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: isUsers
                        ? 'Search users by name, email, or code...'
                        : 'Search roles by name or type...',
                    hintStyle: AppTypography.inter(
                      fontSize: 13,
                      color: const Color(0xFF94A3B8),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    prefixIcon: const Icon(Remix.search_line, size: 18),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Remix.close_circle_fill, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AppErrorWidget(message: _error!, onRetry: _load)
                  : activeList.isEmpty
                      ? AppEmptyState(
                          title:
                              isUsers ? 'No users found' : 'No roles found',
                          message: 'Try adjusting your search or filter.',
                        )
                      : RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: activeList.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              if (isUsers) {
                                final u = visibleUsers[idx];
                                final name = [u['firstName'], u['lastName']]
                                    .where((x) => x != null && '$x'.isNotEmpty)
                                    .join(' ');
                                final email = (u['email'] ?? '').toString();
                                final roleObj = u['role'] is Map
                                    ? (u['role'] as Map)['name']?.toString()
                                    : u['role']?.toString();
                                final dept = u['department'] is Map
                                    ? (u['department'] as Map)['name']
                                        ?.toString()
                                    : null;
                                final st = (u['status'] ?? 'ACTIVE').toString();
                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: AppColors.primary
                                            .withValues(alpha: 0.12),
                                        child: Text(
                                          name.isNotEmpty
                                              ? name[0].toUpperCase()
                                              : 'U',
                                          style: AppTypography.inter(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name.isNotEmpty ? name : email,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.inter(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              [email, dept]
                                                  .where((x) =>
                                                      x != null && x.isNotEmpty)
                                                  .join(' • '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.inter(
                                                fontSize: 12,
                                                color: const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          _StatusBadge(status: st),
                                          if (roleObj != null &&
                                              roleObj.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              roleObj,
                                              style: AppTypography.inter(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              } else {
                                final r = visibleRoles[idx];
                                final roleName =
                                    (r['name'] ?? r['type'] ?? 'Role')
                                        .toString();
                                final type = (r['type'] ?? 'CUSTOM').toString();
                                final permCount = r['_count'] is Map
                                    ? (r['_count'] as Map)['permissions'] ?? 0
                                    : (r['permissions'] is List
                                        ? (r['permissions'] as List).length
                                        : 0);
                                return Material(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => _openRoleDetail(r),
                                    child: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                            color: const Color(0xFFE2E8F0)),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: AppColors.primary
                                                  .withValues(alpha: 0.1),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              Remix.shield_user_line,
                                              color: AppColors.primary,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  roleName,
                                                  style: AppTypography.inter(
                                                    fontSize: 14.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                Text(
                                                  '$type • $permCount permissions',
                                                  style: AppTypography.inter(
                                                    fontSize: 12,
                                                    color:
                                                        const Color(0xFF64748B),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Remix.arrow_right_s_line,
                                            size: 18,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _segBtn({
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
              Text(
                label,
                style: AppTypography.inter(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? AppColors.primary : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 6. TEAMS SCREEN (GET /teams, POST /teams, DELETE /teams/:id)
// ---------------------------------------------------------------------------
class TeamsModuleView extends ConsumerStatefulWidget {
  const TeamsModuleView({super.key});
  @override
  ConsumerState<TeamsModuleView> createState() => _TeamsModuleViewState();
}

class _TeamsModuleViewState extends ConsumerState<TeamsModuleView> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _status = 'ALL';
  List<Map<String, dynamic>> _teams = [];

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(dioProvider).get<Object?>(
        '/teams',
        queryParameters: {'page': 1, 'limit': 100},
      );
      if (!mounted) return;
      setState(() => _teams = _extractList(res.data));
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateTeamSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _TeamFormSheet(),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Team created successfully')),
      );
      _load();
    }
  }

  Future<void> _openEditTeamSheet(Map<String, dynamic> team) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _TeamFormSheet(initialTeam: team),
    );
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Team updated successfully')),
      );
      _load();
    }
  }

  Future<void> _deleteTeam(Map<String, dynamic> team) async {
    final name = (team['name'] ?? 'this team').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Team'),
        content: Text('Delete team "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(dioProvider).delete<Object?>('/teams/${team['id']}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name deleted')),
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  void _openTeamDetail(Map<String, dynamic> team) {
    final name = (team['name'] ?? 'Team').toString();
    final desc = (team['description'] ?? '').toString();
    final leader = team['leader'] is Map
        ? [
            (team['leader'] as Map)['firstName'],
            (team['leader'] as Map)['lastName'],
          ].where((x) => x != null && '$x'.isNotEmpty).join(' ')
        : '—';
    final members = _extractList(team['members']);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: AppTypography.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  _StatusBadge(
                    status: team['isActive'] == false ? 'INACTIVE' : 'ACTIVE',
                  ),
                ],
              ),
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  desc,
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: const Color(0xFF475569),
                  ),
                ),
              ],
              const Divider(height: 22),
              _DetailRow(label: 'Team Lead', value: leader.isNotEmpty ? leader : '—'),
              _DetailRow(label: 'Members', value: '${members.length}'),
              if (members.isNotEmpty) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: members.length,
                    itemBuilder: (_, idx) {
                      final m = members[idx];
                      final emp = m['employee'] is Map
                          ? Map<String, dynamic>.from(m['employee'] as Map)
                          : m;
                      final empName = [emp['firstName'], emp['lastName']]
                          .where((x) => x != null && '$x'.isNotEmpty)
                          .join(' ');
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          '• ${empName.isNotEmpty ? empName : emp['email'] ?? 'Member'}',
                          style: AppTypography.inter(fontSize: 13),
                        ),
                      );
                    },
                  ),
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
    int active = 0;
    int inactive = 0;
    for (final t in _teams) {
      if (t['isActive'] == false) {
        inactive++;
      } else {
        active++;
      }
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final visible = _teams.where((t) {
      final isAct = t['isActive'] != false;
      if (_status == 'ACTIVE' && !isAct) return false;
      if (_status == 'INACTIVE' && isAct) return false;
      if (q.isEmpty) return true;
      final name = (t['name'] ?? '').toString().toLowerCase();
      final leader = t['leader'] is Map
          ? '${(t['leader'] as Map)['firstName'] ?? ''} ${(t['leader'] as Map)['lastName'] ?? ''}'
              .toLowerCase()
          : '';
      return name.contains(q) || leader.contains(q);
    }).toList();

    return Stack(
      children: [
        Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      _EmpStatPill(
                        label: 'Total',
                        count: _teams.length,
                        color: AppColors.textPrimary,
                        bg: const Color(0xFFF1F5F9),
                        selected: _status == 'ALL',
                        onTap: () => setState(() => _status = 'ALL'),
                      ),
                      const SizedBox(width: 8),
                      _EmpStatPill(
                        label: 'Active',
                        count: active,
                        color: const Color(0xFF166534),
                        bg: const Color(0xFFDCFCE7),
                        selected: _status == 'ACTIVE',
                        onTap: () => setState(() => _status = 'ACTIVE'),
                      ),
                      const SizedBox(width: 8),
                      _EmpStatPill(
                        label: 'Inactive',
                        count: inactive,
                        color: const Color(0xFF991B1B),
                        bg: const Color(0xFFFEE2E2),
                        selected: _status == 'INACTIVE',
                        onTap: () => setState(() => _status = 'INACTIVE'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search team name or leader...',
                        hintStyle: AppTypography.inter(
                          fontSize: 13,
                          color: const Color(0xFF94A3B8),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        prefixIcon: const Icon(Remix.search_line, size: 18),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Remix.close_circle_fill,
                                    size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? AppErrorWidget(message: _error!, onRetry: _load)
                      : visible.isEmpty
                          ? const AppEmptyState(
                              title: 'No teams found',
                              message: 'Create a team or adjust your search.',
                            )
                          : RefreshIndicator(
                              color: AppColors.primary,
                              onRefresh: _load,
                              child: ListView.separated(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 16, 16, 88),
                                itemCount: visible.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, idx) {
                                  final t = visible[idx];
                                  final name = (t['name'] ?? 'Team').toString();
                                  final leader = t['leader'] is Map
                                      ? [
                                          (t['leader'] as Map)['firstName'],
                                          (t['leader'] as Map)['lastName'],
                                        ]
                                          .where(
                                              (x) => x != null && '$x'.isNotEmpty)
                                          .join(' ')
                                      : '';
                                  final counts = t['_count'] is Map
                                      ? t['_count'] as Map
                                      : const {};
                                  final membersCount = counts['members'] ??
                                      (t['members'] is List
                                          ? (t['members'] as List).length
                                          : 0);
                                  final isAct = t['isActive'] != false;

                                  return Material(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () => _openTeamDetail(t),
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                              color: const Color(0xFFE2E8F0)),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: AppColors.primary
                                                    .withValues(alpha: 0.1),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Icon(
                                                Remix.group_line,
                                                color: AppColors.primary,
                                                size: 20,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    name,
                                                    style: AppTypography.inter(
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    [
                                                      if (leader.isNotEmpty)
                                                        'Lead: $leader',
                                                      '$membersCount members',
                                                    ].join(' • '),
                                                    style: AppTypography.inter(
                                                      fontSize: 12,
                                                      color: const Color(
                                                          0xFF64748B),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            _StatusBadge(
                                              status: isAct
                                                  ? 'ACTIVE'
                                                  : 'INACTIVE',
                                            ),
                                            const SizedBox(width: 4),
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              onTap: () =>
                                                  _openEditTeamSheet(t),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(4),
                                                child: Icon(
                                                  Remix.edit_line,
                                                  size: 16,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              onTap: () => _deleteTeam(t),
                                              child: const Padding(
                                                padding: EdgeInsets.all(4),
                                                child: Icon(
                                                  Remix.delete_bin_6_line,
                                                  size: 16,
                                                  color: Color(0xFFDC2626),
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
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add_team_fab',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            onPressed: _openCreateTeamSheet,
            icon: const Icon(Remix.group_2_line, size: 18),
            label: Text(
              'Add Team',
              style: AppTypography.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TeamFormSheet extends ConsumerStatefulWidget {
  const _TeamFormSheet({this.initialTeam});
  final Map<String, dynamic>? initialTeam;

  @override
  ConsumerState<_TeamFormSheet> createState() => _TeamFormSheetState();
}

class _TeamFormSheetState extends ConsumerState<_TeamFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _submitting = false;
  bool _isActive = true;
  int? _leaderId;
  String? _error;
  List<Map<String, dynamic>> _employees = [];

  bool get _isEdit => widget.initialTeam != null;

  @override
  void initState() {
    super.initState();
    final t = widget.initialTeam;
    if (t != null) {
      _nameCtrl.text = (t['name'] ?? '').toString();
      _descCtrl.text = (t['description'] ?? '').toString();
      _isActive = t['isActive'] != false;
      final leaderRaw = t['leaderId'] ??
          (t['leader'] is Map ? (t['leader'] as Map)['id'] : null);
      _leaderId = leaderRaw is int ? leaderRaw : int.tryParse('$leaderRaw');
    }
    _loadEmployees();
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await ref.read(dioProvider).get<Object?>(
        '/employees',
        queryParameters: {'page': 1, 'limit': 100, 'status': 'ACTIVE'},
      );
      if (!mounted) return;
      setState(() => _employees = _extractList(res.data));
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final payload = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        if (_descCtrl.text.trim().isNotEmpty)
          'description': _descCtrl.text.trim(),
        if (_leaderId != null) 'leaderId': _leaderId,
        'isActive': _isActive,
      };
      if (_isEdit) {
        await ref.read(dioProvider).put<Object?>(
              '/teams/${widget.initialTeam!['id']}',
              data: payload,
            );
      } else {
        await ref.read(dioProvider).post<Object?>('/teams', data: payload);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  _isEdit ? 'Edit Team' : 'Create Team',
                  style: AppTypography.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: AppTypography.inter(
                      fontSize: 12.5,
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameCtrl,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: InputDecoration(
                    labelText: 'Team Name *',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Description',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (_employees.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: _employees.any((e) =>
                            (e['id'] is int
                                ? e['id']
                                : int.tryParse('${e['id']}')) ==
                            _leaderId)
                        ? _leaderId
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Team Lead',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Select Team Lead'),
                      ),
                      ..._employees.map((e) {
                        final id = e['id'] is int
                            ? e['id'] as int
                            : int.tryParse('${e['id']}');
                        final empName = [e['firstName'], e['lastName']]
                            .where((x) => x != null && '$x'.isNotEmpty)
                            .join(' ');
                        return DropdownMenuItem<int?>(
                          value: id,
                          child: Text(
                            empName.isNotEmpty
                                ? empName
                                : '${e['email'] ?? 'Employee'}',
                          ),
                        );
                      }),
                    ],
                    onChanged: (v) => setState(() => _leaderId = v),
                  ),
                ],
                if (_isEdit) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: const Color(0xFFF8FAFC),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile.adaptive(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      title: Text(
                        'Team Active',
                        style: AppTypography.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      value: _isActive,
                      activeTrackColor: AppColors.primary,
                      onChanged: (v) => setState(() => _isActive = v),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(_isEdit ? 'Save Changes' : 'Create Team'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 7. ATTENDANCE & LEAVES SCREEN (GET /admin/hrms/live-dashboard + GET /leaves)
// ---------------------------------------------------------------------------
class AttendanceLeavesModuleView extends ConsumerStatefulWidget {
  const AttendanceLeavesModuleView({super.key});
  @override
  ConsumerState<AttendanceLeavesModuleView> createState() =>
      _AttendanceLeavesModuleViewState();
}

class _AttendanceLeavesModuleViewState
    extends ConsumerState<AttendanceLeavesModuleView> {
  final _searchCtrl = TextEditingController();
  int _tab = 0; // 0 = Attendance, 1 = Leaves
  bool _loading = true;
  String? _error;
  String _attFilter = 'ALL';
  String _leaveFilter = 'ALL';
  DateTime _selectedDate = DateTime.now();
  Map<String, dynamic> _attSummary = const {};
  List<Map<String, dynamic>> _attEmployees = [];
  List<Map<String, dynamic>> _leaves = [];

  Future<void> _pickAttDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedDate = picked);
    _load();
  }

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    try {
      final res = await Future.wait([
        ref
            .read(dioProvider)
            .get<Object?>(
              '/admin/hrms/live-dashboard',
              queryParameters: {'date': dateStr},
            )
            .catchError(
              (_) => Response<Object?>(
                requestOptions:
                    RequestOptions(path: '/admin/hrms/live-dashboard'),
                data: null,
              ),
            ),
        ref.read(dioProvider).get<Object?>(
          '/leaves',
          queryParameters: {'page': 1, 'limit': 100},
        ).catchError(
          (_) => Response<Object?>(
            requestOptions: RequestOptions(path: '/leaves'),
            data: const [],
          ),
        ),
        ref
            .read(dioProvider)
            .get<Object?>('/reports/summary')
            .catchError(
              (_) => Response<Object?>(
                requestOptions: RequestOptions(path: '/reports/summary'),
                data: null,
              ),
            ),
      ]);
      if (!mounted) return;
      var live = _unwrap(res[0].data);
      var attEmployees = _extractList(live['employees']);
      var attSummary = live['summary'] is Map
          ? Map<String, dynamic>.from(live['summary'] as Map)
          : const <String, dynamic>{};

      // If SUPER_ADMIN's default first customer has no employees, try resolving customerId from /employees.
      if (attEmployees.isEmpty) {
        try {
          final empRes = await ref.read(dioProvider).get<Object?>(
            '/employees',
            queryParameters: {'page': 1, 'limit': 5},
          );
          final empList = _extractList(empRes.data);
          final firstCustId = empList.isNotEmpty
              ? (empList.first['customerId'] ??
                  (empList.first['customer'] is Map
                      ? (empList.first['customer'] as Map)['id']
                      : null))
              : null;
          if (firstCustId != null) {
            final retryLive = await ref.read(dioProvider).get<Object?>(
              '/admin/hrms/live-dashboard',
              queryParameters: {'customerId': firstCustId, 'date': dateStr},
            );
            final retried = _unwrap(retryLive.data);
            final retriedEmps = _extractList(retried['employees']);
            if (retriedEmps.isNotEmpty || retried['summary'] is Map) {
              live = retried;
              attEmployees = retriedEmps;
              attSummary = retried['summary'] is Map
                  ? Map<String, dynamic>.from(retried['summary'] as Map)
                  : attSummary;
            }
          }
        } catch (_) {}
      }

      if (attSummary.isEmpty) {
        final rep = _unwrap(res[2].data);
        if (rep['attendance'] is Map) {
          attSummary = Map<String, dynamic>.from(rep['attendance'] as Map);
        }
      }

      if (!mounted) return;
      setState(() {
        _attSummary = attSummary;
        _attEmployees = attEmployees;
        _leaves = _extractList(res[1].data);
      });
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decideLeave(dynamic id, String action) async {
    try {
      await ref.read(dioProvider).post<Object?>(
        '/company-admin/requests/LEAVE/$id/decision',
        data: {
          'action': action,
          'reason': action == 'REJECT' ? 'Rejected by Admin' : 'Approved',
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Leave $action')),
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final present = (_attSummary['present'] ?? 0) as num;
    final late = (_attSummary['late'] ?? 0) as num;
    final absent = (_attSummary['absent'] ?? 0) as num;
    final onLeave = (_attSummary['onLeave'] ?? 0) as num;

    int pendingLeaves = 0;
    int approvedLeaves = 0;
    for (final l in _leaves) {
      final st = (l['status'] ?? 'PENDING').toString().toUpperCase();
      if (st == 'PENDING') pendingLeaves++;
      if (st == 'APPROVED') approvedLeaves++;
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final visibleAtt = _attEmployees.where((e) {
      final attSt = (e['attendanceStatus'] ?? e['status'] ?? '')
          .toString()
          .toUpperCase();
      final isLate = e['isLate'] == true;
      if (_attFilter == 'LATE' && !isLate && !attSt.contains('LATE')) {
        return false;
      } else if (_attFilter != 'ALL' &&
          _attFilter != 'LATE' &&
          !attSt.contains(_attFilter)) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (e['name'] ??
              '${e['firstName'] ?? ''} ${e['lastName'] ?? ''}')
          .toString()
          .toLowerCase();
      final dept = (e['department'] is Map
              ? (e['department'] as Map)['name']
              : e['department'] ?? '')
          .toString()
          .toLowerCase();
      return name.contains(q) || dept.contains(q);
    }).toList();

    final visibleLeaves = _leaves.where((l) {
      final st = (l['status'] ?? 'PENDING').toString().toUpperCase();
      if (_leaveFilter != 'ALL' && st != _leaveFilter) return false;
      if (q.isEmpty) return true;
      final emp = l['employee'] is Map
          ? '${(l['employee'] as Map)['firstName'] ?? ''} ${(l['employee'] as Map)['lastName'] ?? ''}'
              .toLowerCase()
          : '';
      return emp.contains(q);
    }).toList();

    final isAtt = _tab == 0;
    final activeItems = isAtt ? visibleAtt : visibleLeaves;

    return Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _tabPill(
                      label: 'Attendance',
                      icon: Remix.calendar_check_line,
                      selected: isAtt,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    _tabPill(
                      label: 'Leaves ($pendingLeaves)',
                      icon: Remix.calendar_event_line,
                      selected: !isAtt,
                      onTap: () => setState(() => _tab = 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (isAtt)
                Row(
                  children: [
                    _EmpStatPill(
                      label: 'Present',
                      count: present.toInt(),
                      color: const Color(0xFF166534),
                      bg: const Color(0xFFDCFCE7),
                      selected: _attFilter == 'PRESENT',
                      onTap: () => setState(() => _attFilter =
                          _attFilter == 'PRESENT' ? 'ALL' : 'PRESENT'),
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Late',
                      count: late.toInt(),
                      color: const Color(0xFFB45309),
                      bg: const Color(0xFFFEF3C7),
                      selected: _attFilter == 'LATE',
                      onTap: () => setState(() =>
                          _attFilter = _attFilter == 'LATE' ? 'ALL' : 'LATE'),
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Absent',
                      count: absent.toInt(),
                      color: const Color(0xFF991B1B),
                      bg: const Color(0xFFFEE2E2),
                      selected: _attFilter == 'ABSENT',
                      onTap: () => setState(() => _attFilter =
                          _attFilter == 'ABSENT' ? 'ALL' : 'ABSENT'),
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Leave',
                      count: onLeave.toInt(),
                      color: const Color(0xFF1D4ED8),
                      bg: const Color(0xFFDBEAFE),
                      selected: _attFilter == 'LEAVE',
                      onTap: () => setState(() => _attFilter =
                          _attFilter == 'LEAVE' ? 'ALL' : 'LEAVE'),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    _EmpStatPill(
                      label: 'Total',
                      count: _leaves.length,
                      color: AppColors.textPrimary,
                      bg: const Color(0xFFF1F5F9),
                      selected: _leaveFilter == 'ALL',
                      onTap: () => setState(() => _leaveFilter = 'ALL'),
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Pending',
                      count: pendingLeaves,
                      color: const Color(0xFFB45309),
                      bg: const Color(0xFFFEF3C7),
                      selected: _leaveFilter == 'PENDING',
                      onTap: () => setState(() => _leaveFilter = 'PENDING'),
                    ),
                    const SizedBox(width: 6),
                    _EmpStatPill(
                      label: 'Approved',
                      count: approvedLeaves,
                      color: const Color(0xFF166534),
                      bg: const Color(0xFFDCFCE7),
                      selected: _leaveFilter == 'APPROVED',
                      onTap: () => setState(() => _leaveFilter = 'APPROVED'),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: isAtt
                              ? 'Search employee attendance...'
                              : 'Search leave requests...',
                          hintStyle: AppTypography.inter(
                            fontSize: 13,
                            color: const Color(0xFF94A3B8),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          prefixIcon: const Icon(Remix.search_line, size: 18),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Remix.close_circle_fill,
                                      size: 18),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (isAtt) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _pickAttDate,
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Remix.calendar_line,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              DateFormat('d MMM').format(_selectedDate),
                              style: AppTypography.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AppErrorWidget(message: _error!, onRetry: _load)
                  : activeItems.isEmpty
                      ? AppEmptyState(
                          title: isAtt
                              ? 'No attendance records'
                              : 'No leave requests',
                          message: 'Try adjusting your search or filter.',
                        )
                      : RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: activeItems.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              if (isAtt) {
                                final e = visibleAtt[idx];
                                final name = (e['name'] ??
                                        '${e['firstName'] ?? ''} ${e['lastName'] ?? ''}')
                                    .toString()
                                    .trim();
                                final deptRaw = e['department'] is Map
                                    ? (e['department'] as Map)['name']
                                    : e['department'];
                                final dept =
                                    (deptRaw ?? e['designation'] ?? '')
                                        .toString();
                                final isLate = e['isLate'] == true;
                                final st = isLate
                                    ? 'LATE'
                                    : (e['attendanceStatus'] ??
                                            e['currentStatus'] ??
                                            e['status'] ??
                                            'ABSENT')
                                        .toString();
                                final rawPunch = (e['punchIn'] ??
                                        e['punchInTime'] ??
                                        e['checkIn'] ??
                                        '')
                                    .toString();
                                final punchDt = DateTime.tryParse(rawPunch);
                                final punchIn = punchDt != null
                                    ? DateFormat('hh:mm a')
                                        .format(punchDt.toLocal())
                                    : rawPunch;
                                final rawOut =
                                    (e['punchOut'] ?? '').toString();
                                final outDt = DateTime.tryParse(rawOut);
                                final punchOut = outDt != null
                                    ? DateFormat('hh:mm a')
                                        .format(outDt.toLocal())
                                    : '';
                                final workMins = e['workingMinutes'] is num
                                    ? (e['workingMinutes'] as num).toInt()
                                    : 0;
                                final workText = workMins > 0
                                    ? '${workMins ~/ 60}h ${workMins % 60}m'
                                    : '';
                                final lateMins = e['lateMinutes'] is num
                                    ? (e['lateMinutes'] as num).toInt()
                                    : 0;
                                final meta = [
                                  if (dept.isNotEmpty) dept,
                                  if (punchIn.isNotEmpty) 'In: $punchIn',
                                  if (punchOut.isNotEmpty) 'Out: $punchOut',
                                  if (workText.isNotEmpty) workText,
                                  if (isLate && lateMins > 0) '${lateMins}m late',
                                ].join(' • ');
                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: AppColors.primary
                                            .withValues(alpha: 0.12),
                                        child: Text(
                                          name.isNotEmpty
                                              ? name[0].toUpperCase()
                                              : 'E',
                                          style: AppTypography.inter(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name.isNotEmpty
                                                  ? name
                                                  : 'Employee',
                                              style: AppTypography.inter(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            if (meta.isNotEmpty)
                                              Text(
                                                meta,
                                                style: AppTypography.inter(
                                                  fontSize: 12,
                                                  color:
                                                      const Color(0xFF64748B),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      _StatusBadge(status: st),
                                    ],
                                  ),
                                );
                              } else {
                                final l = visibleLeaves[idx];
                                final emp = l['employee'] is Map
                                    ? l['employee'] as Map
                                    : const {};
                                final empName = [
                                  emp['firstName'],
                                  emp['lastName'],
                                ].where((x) => x != null && '$x'.isNotEmpty).join(' ');
                                final st =
                                    (l['status'] ?? 'PENDING').toString();
                                final isPending =
                                    st.toUpperCase() == 'PENDING';
                                final type = l['leaveType'] is Map
                                    ? (l['leaveType'] as Map)['name']
                                            ?.toString() ??
                                        'Leave'
                                    : (l['leaveType'] ?? 'Leave').toString();
                                final from = DateTime.tryParse(
                                    (l['fromDate'] ?? '').toString());
                                final to = DateTime.tryParse(
                                    (l['toDate'] ?? '').toString());
                                final dateRange = (from != null && to != null)
                                    ? '${DateFormat('d MMM').format(from.toLocal())} – ${DateFormat('d MMM').format(to.toLocal())}'
                                    : '';
                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              empName.isNotEmpty
                                                  ? empName
                                                  : 'Employee',
                                              style: AppTypography.inter(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          _StatusBadge(status: st),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        [
                                          type,
                                          if (dateRange.isNotEmpty) dateRange,
                                        ].join(' • '),
                                        style: AppTypography.inter(
                                          fontSize: 12,
                                          color: const Color(0xFF64748B),
                                        ),
                                      ),
                                      if ((l['reason'] ?? '')
                                          .toString()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          '${l['reason']}',
                                          style: AppTypography.inter(
                                            fontSize: 12,
                                            color: const Color(0xFF475569),
                                          ),
                                        ),
                                      ],
                                      if (isPending) ...[
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      AppColors.primary,
                                                ),
                                                onPressed: () => _decideLeave(
                                                    l['id'], 'APPROVE'),
                                                child: const Text('Approve'),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: OutlinedButton(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor:
                                                      const Color(0xFFDC2626),
                                                  side: const BorderSide(
                                                      color: Color(0xFFFECACA)),
                                                ),
                                                onPressed: () => _decideLeave(
                                                    l['id'], 'REJECT'),
                                                child: const Text('Reject'),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _tabPill({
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
              Text(
                label,
                style: AppTypography.inter(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? AppColors.primary : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 8. REMOTE ACCESS SCREEN (GET/POST /remote-requests, PATCH approve/reject)
// ---------------------------------------------------------------------------
class RemoteAccessModuleView extends ConsumerStatefulWidget {
  const RemoteAccessModuleView({super.key});
  @override
  ConsumerState<RemoteAccessModuleView> createState() =>
      _RemoteAccessModuleViewState();
}

class _RemoteAccessModuleViewState
    extends ConsumerState<RemoteAccessModuleView> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _status = 'ALL';
  List<Map<String, dynamic>> _requests = [];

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(dioProvider).get<Object?>(
        '/remote-requests',
        queryParameters: {'page': 1, 'limit': 100},
      );
      if (!mounted) return;
      setState(() => _requests = _extractList(res.data));
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAddSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _AddRemoteAccessSheet(),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Remote access request created')),
      );
      _load();
    }
  }

  Future<void> _approve(dynamic id) async {
    try {
      await ref
          .read(dioProvider)
          .patch<Object?>('/remote-requests/$id/approve');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Remote access approved')),
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  Future<void> _reject(dynamic id) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectRemoteDialog(),
    );
    if (reason == null || reason.trim().isEmpty || !mounted) return;
    try {
      await ref.read(dioProvider).patch<Object?>(
        '/remote-requests/$id/reject',
        data: {'rejectionReason': reason.trim()},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Remote access rejected')),
      );
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    int pending = 0;
    int approved = 0;
    int rejected = 0;
    for (final r in _requests) {
      final st = (r['status'] ?? 'PENDING').toString().toUpperCase();
      if (st == 'PENDING') pending++;
      if (st == 'APPROVED') approved++;
      if (st == 'REJECTED') rejected++;
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final visible = _requests.where((r) {
      final st = (r['status'] ?? 'PENDING').toString().toUpperCase();
      if (_status != 'ALL' && st != _status) return false;
      if (q.isEmpty) return true;
      final emp = r['employee'] is Map
          ? '${(r['employee'] as Map)['name'] ?? ''} ${(r['employee'] as Map)['firstName'] ?? ''} ${(r['employee'] as Map)['lastName'] ?? ''}'
              .toLowerCase()
          : '';
      final topEmp = (r['employeeName'] ?? r['employeeCode'] ?? '')
          .toString()
          .toLowerCase();
      final reason = (r['reason'] ?? '').toString().toLowerCase();
      return emp.contains(q) || topEmp.contains(q) || reason.contains(q);
    }).toList();

    return Stack(
      children: [
        Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      _EmpStatPill(
                        label: 'Total',
                        count: _requests.length,
                        color: AppColors.textPrimary,
                        bg: const Color(0xFFF1F5F9),
                        selected: _status == 'ALL',
                        onTap: () => setState(() => _status = 'ALL'),
                      ),
                      const SizedBox(width: 6),
                      _EmpStatPill(
                        label: 'Pending',
                        count: pending,
                        color: const Color(0xFFB45309),
                        bg: const Color(0xFFFEF3C7),
                        selected: _status == 'PENDING',
                        onTap: () => setState(() => _status = 'PENDING'),
                      ),
                      const SizedBox(width: 6),
                      _EmpStatPill(
                        label: 'Approved',
                        count: approved,
                        color: const Color(0xFF166534),
                        bg: const Color(0xFFDCFCE7),
                        selected: _status == 'APPROVED',
                        onTap: () => setState(() => _status = 'APPROVED'),
                      ),
                      const SizedBox(width: 6),
                      _EmpStatPill(
                        label: 'Rejected',
                        count: rejected,
                        color: const Color(0xFF991B1B),
                        bg: const Color(0xFFFEE2E2),
                        selected: _status == 'REJECTED',
                        onTap: () => setState(() => _status = 'REJECTED'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 44,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search employee or reason...',
                        hintStyle: AppTypography.inter(
                          fontSize: 13,
                          color: const Color(0xFF94A3B8),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        prefixIcon: const Icon(Remix.search_line, size: 18),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Remix.close_circle_fill,
                                    size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? AppErrorWidget(message: _error!, onRetry: _load)
                      : visible.isEmpty
                          ? const AppEmptyState(
                              title: 'No remote access requests',
                              message:
                                  'Add a remote work request or adjust your filter.',
                            )
                          : RefreshIndicator(
                              color: AppColors.primary,
                              onRefresh: _load,
                              child: ListView.separated(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 16, 16, 88),
                                itemCount: visible.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, idx) {
                                  final r = visible[idx];
                                  final emp = r['employee'] is Map
                                      ? r['employee'] as Map
                                      : const {};
                                  final joinedFirstLast = [
                                    emp['firstName'],
                                    emp['lastName'],
                                  ]
                                      .where((x) => x != null && '$x'.isNotEmpty)
                                      .join(' ');
                                  final empName = (r['employeeName'] ??
                                          emp['name'] ??
                                          (joinedFirstLast.isNotEmpty
                                              ? joinedFirstLast
                                              : ''))
                                      .toString()
                                      .trim();
                                  final empCode = (r['employeeCode'] ??
                                          emp['employeeCode'] ??
                                          '')
                                      .toString();
                                  final empDept = (r['department'] ??
                                          emp['department'] ??
                                          '')
                                      .toString();
                                  final st =
                                      (r['status'] ?? 'PENDING').toString();
                                  final isPending =
                                      st.toUpperCase() == 'PENDING';
                                  final from = DateTime.tryParse(
                                      (r['fromDate'] ?? '').toString());
                                  final to = DateTime.tryParse(
                                      (r['toDate'] ?? '').toString());
                                  final dateText = (from != null && to != null)
                                      ? '${DateFormat('d MMM').format(from.toLocal())} – ${DateFormat('d MMM yyyy').format(to.toLocal())}'
                                      : '';
                                  final timeWindow = [
                                    r['startTime'],
                                    r['endTime'],
                                  ]
                                      .where((x) => x != null && '$x'.isNotEmpty)
                                      .join(' - ');
                                  return Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                          color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 36,
                                              height: 36,
                                              decoration: BoxDecoration(
                                                color: AppColors.primary
                                                    .withValues(alpha: 0.1),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Icon(
                                                Remix.home_wifi_line,
                                                size: 18,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    empName.isNotEmpty
                                                        ? empName
                                                        : 'Employee',
                                                    style: AppTypography.inter(
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  if (empCode.isNotEmpty ||
                                                      empDept.isNotEmpty)
                                                    Text(
                                                      [
                                                        if (empCode.isNotEmpty)
                                                          empCode,
                                                        if (empDept.isNotEmpty)
                                                          empDept,
                                                      ].join(' • '),
                                                      style:
                                                          AppTypography.inter(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: const Color(
                                                            0xFF475569),
                                                      ),
                                                    ),
                                                  if (dateText.isNotEmpty)
                                                    Text(
                                                      [
                                                        dateText,
                                                        if (timeWindow
                                                            .isNotEmpty)
                                                          timeWindow,
                                                      ].join(' • '),
                                                      style:
                                                          AppTypography.inter(
                                                        fontSize: 12,
                                                        color: const Color(
                                                            0xFF64748B),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            _StatusBadge(status: st),
                                          ],
                                        ),
                                        if ((r['reason'] ?? '')
                                            .toString()
                                            .isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            '${r['reason']}',
                                            style: AppTypography.inter(
                                              fontSize: 12.5,
                                              color: const Color(0xFF475569),
                                            ),
                                          ),
                                        ],
                                        if (isPending) ...[
                                          const SizedBox(height: 10),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: FilledButton(
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.primary,
                                                  ),
                                                  onPressed: () =>
                                                      _approve(r['id']),
                                                  child: const Text('Approve'),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: OutlinedButton(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    foregroundColor:
                                                        const Color(0xFFDC2626),
                                                    side: const BorderSide(
                                                        color:
                                                            Color(0xFFFECACA)),
                                                  ),
                                                  onPressed: () =>
                                                      _reject(r['id']),
                                                  child: const Text('Reject'),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add_remote_fab',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            onPressed: _openAddSheet,
            icon: const Icon(Remix.home_wifi_line, size: 18),
            label: Text(
              'Add Remote Access',
              style: AppTypography.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RejectRemoteDialog extends StatefulWidget {
  const _RejectRemoteDialog();

  @override
  State<_RejectRemoteDialog> createState() => _RejectRemoteDialogState();
}

class _RejectRemoteDialogState extends State<_RejectRemoteDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject Remote Request'),
      content: TextField(
        controller: _ctrl,
        maxLines: 3,
        decoration: const InputDecoration(
          hintText: 'Enter rejection reason...',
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
            final t = _ctrl.text.trim();
            if (t.isEmpty) return;
            Navigator.of(context).pop(t);
          },
          child: const Text('Reject'),
        ),
      ],
    );
  }
}

class _AddRemoteAccessSheet extends ConsumerStatefulWidget {
  const _AddRemoteAccessSheet();

  @override
  ConsumerState<_AddRemoteAccessSheet> createState() =>
      _AddRemoteAccessSheetState();
}

class _AddRemoteAccessSheetState extends ConsumerState<_AddRemoteAccessSheet> {
  final _formKey = GlobalKey<FormState>();
  final _startTimeCtrl = TextEditingController(text: '09:00 AM');
  final _endTimeCtrl = TextEditingController(text: '06:00 PM');
  final _reasonCtrl = TextEditingController();

  int? _employeeId;
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  bool _submitting = false;
  String? _error;
  List<Map<String, dynamic>> _employees = [];

  @override
  void initState() {
    super.initState();
    _loadEmployees();
  }

  @override
  void dispose() {
    _startTimeCtrl.dispose();
    _endTimeCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await ref.read(dioProvider).get<Object?>(
        '/employees',
        queryParameters: {'page': 1, 'limit': 100, 'status': 'ACTIVE'},
      );
      if (!mounted) return;
      setState(() => _employees = _extractList(res.data));
    } catch (_) {}
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_employeeId == null) {
      setState(() => _error = 'Please select an employee');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final days = _toDate.difference(_fromDate).inDays + 1;
      await ref.read(dioProvider).post<Object?>(
        '/remote-requests',
        data: {
          'employeeId': _employeeId,
          'fromDate': DateFormat('yyyy-MM-dd').format(_fromDate),
          'toDate': DateFormat('yyyy-MM-dd').format(_toDate),
          if (_startTimeCtrl.text.trim().isNotEmpty)
            'startTime': _startTimeCtrl.text.trim(),
          if (_endTimeCtrl.text.trim().isNotEmpty)
            'endTime': _endTimeCtrl.text.trim(),
          'days': days < 1 ? 1 : days,
          if (_reasonCtrl.text.trim().isNotEmpty)
            'reason': _reasonCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = _errMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Add Remote Access',
                  style: AppTypography.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: AppTypography.inter(
                      fontSize: 12.5,
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _employeeId,
                  decoration: InputDecoration(
                    labelText: 'Employee *',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Select Employee'),
                    ),
                    ..._employees.map((e) {
                      final id = e['id'] is int
                          ? e['id'] as int
                          : int.tryParse('${e['id']}');
                      final name = [e['firstName'], e['lastName']]
                          .where((x) => x != null && '$x'.isNotEmpty)
                          .join(' ');
                      return DropdownMenuItem<int?>(
                        value: id,
                        child: Text(
                          name.isNotEmpty
                              ? name
                              : '${e['email'] ?? 'Employee'}',
                        ),
                      );
                    }),
                  ],
                  onChanged: (v) => setState(() => _employeeId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickDate(true),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'From Date *',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            DateFormat('d MMM yyyy').format(_fromDate),
                            style: AppTypography.inter(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickDate(false),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'To Date *',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            DateFormat('d MMM yyyy').format(_toDate),
                            style: AppTypography.inter(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _startTimeCtrl,
                        decoration: InputDecoration(
                          labelText: 'Start Time',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _endTimeCtrl,
                        decoration: InputDecoration(
                          labelText: 'End Time',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _reasonCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Reason',
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Submit Remote Access'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
