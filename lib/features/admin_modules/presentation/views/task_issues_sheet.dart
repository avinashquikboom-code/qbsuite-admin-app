import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_widgets.dart';

String _issueErr(Object e) {
  if (e is DioException) {
    return (e.error is AppFailure ? e.error! as AppFailure : AppFailure.fromDio(e))
        .message;
  }
  return e.toString();
}

Map<String, dynamic> _issueUnwrap(dynamic raw) {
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

List<Map<String, dynamic>> _issueList(dynamic raw) {
  if (raw is List) {
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  final map = _issueUnwrap(raw);
  final list = map['items'] ?? map['data'] ?? map['records'];
  if (list is List) {
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  return const [];
}

class TaskIssuesSection extends ConsumerStatefulWidget {
  const TaskIssuesSection({
    super.key,
    required this.taskId,
    required this.projectId,
    required this.onChanged,
  });

  final int taskId;
  final int projectId;
  final VoidCallback onChanged;

  @override
  ConsumerState<TaskIssuesSection> createState() => _TaskIssuesSectionState();
}

class _TaskIssuesSectionState extends ConsumerState<TaskIssuesSection> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _issues = [];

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
      final res = await ref.read(dioProvider).get<Object?>(
        '/hrm/projects/issues',
        queryParameters: {'relatedTaskId': widget.taskId, 'limit': 100},
      );
      if (!mounted) return;
      setState(() => _issues = _issueList(res.data));
    } catch (e) {
      if (mounted) setState(() => _error = _issueErr(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openReportSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => ReportIssueSheet(
        taskId: widget.taskId,
        projectId: widget.projectId,
      ),
    );
    if (created == true) {
      await _load();
      widget.onChanged();
    }
  }

  Future<void> _openIssueDetail(int issueId) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => IssueTrackingSheet(issueId: issueId),
    );
    if (changed == true) {
      await _load();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _issues.length;
    final resolvedCount = _issues
        .where(
          (i) => const {'FIXED', 'CLOSED', 'RESOLVED'}
              .contains((i['status'] ?? '').toString().toUpperCase()),
        )
        .length;
    final openCount = total - resolvedCount;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Remix.bug_line,
                size: 17,
                color: Color(0xFFDC2626),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Issues & Bugs',
                  style: AppTypography.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _openReportSheet,
                icon: const Icon(Remix.add_line, size: 15),
                label: const Text('Report Issue / Bug'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  textStyle: AppTypography.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _MiniCountChip(
                label: 'Reported',
                count: total,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              _MiniCountChip(
                label: 'Open',
                count: openCount,
                color: const Color(0xFFD97706),
              ),
              const SizedBox(width: 8),
              _MiniCountChip(
                label: 'Resolved',
                count: resolvedCount,
                color: const Color(0xFF16A34A),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: AppLoader()),
            )
          else if (_error != null)
            AppErrorWidget(message: _error!, onRetry: _load)
          else if (_issues.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'No issues reported against this completed task yet.',
                style: AppTypography.inter(
                  fontSize: 12,
                  color: const Color(0xFF64748B),
                ),
              ),
            )
          else
            ..._issues.map((issue) {
              final id = (issue['id'] as num?)?.toInt();
              final title = (issue['title'] ?? 'Issue').toString();
              final status =
                  (issue['status'] ?? 'OPEN').toString().toUpperCase();
              final priority =
                  (issue['priority'] ?? 'MEDIUM').toString().toUpperCase();
              final type = (issue['issueType'] ?? 'BUG')
                  .toString()
                  .replaceAll('_', ' ');
              final assignee = issue['assignedTo'] is Map
                  ? '${(issue['assignedTo'] as Map)['firstName'] ?? ''} ${(issue['assignedTo'] as Map)['lastName'] ?? ''}'
                      .trim()
                  : 'Unassigned';
              final attCount = issue['attachmentsJson'] is List
                  ? (issue['attachmentsJson'] as List).length
                  : 0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: id != null ? () => _openIssueDetail(id) : null,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                '#${id ?? '-'} · $title',
                                style: AppTypography.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _IssueStatusPill(status: status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              type,
                              style: AppTypography.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                            Text(
                              '• $priority',
                              style: AppTypography.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            Text(
                              '• ${assignee.isEmpty ? 'Unassigned' : assignee}',
                              style: AppTypography.inter(
                                fontSize: 11,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            if (attCount > 0)
                              Text(
                                '• $attCount screenshot${attCount > 1 ? 's' : ''}',
                                style: AppTypography.inter(
                                  fontSize: 11,
                                  color: const Color(0xFF2563EB),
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
        ],
      ),
    );
  }
}

class ReportIssueSheet extends ConsumerStatefulWidget {
  const ReportIssueSheet({
    super.key,
    required this.taskId,
    required this.projectId,
  });

  final int taskId;
  final int projectId;

  @override
  ConsumerState<ReportIssueSheet> createState() => _ReportIssueSheetState();
}

class _ReportIssueSheetState extends ConsumerState<ReportIssueSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _stepsCtrl = TextEditingController();
  final _expectedCtrl = TextEditingController();
  final _actualCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _issueType = 'BUG';
  String _priority = 'MEDIUM';
  int? _assignedToId;
  List<Map<String, dynamic>> _developers = [];
  final List<XFile> _pickedImages = [];
  bool _submitting = false;
  double _uploadProgress = 0;

  static const _issueTypes = [
    ('BUG', 'Bug'),
    ('UI_UX_ISSUE', 'UI/UX Issue'),
    ('FUNCTIONAL_ISSUE', 'Functional Issue'),
    ('PERFORMANCE_ISSUE', 'Performance Issue'),
    ('ENHANCEMENT_REQUEST', 'Enhancement Request'),
    ('OTHER', 'Other'),
  ];

  @override
  void initState() {
    super.initState();
    _loadDevelopers();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _stepsCtrl.dispose();
    _expectedCtrl.dispose();
    _actualCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDevelopers() async {
    try {
      final res = await ref.read(dioProvider).get<Object?>(
            '/hrm/projects/resources/available-employees',
          );
      if (!mounted) return;
      setState(() => _developers = _issueList(res.data));
    } catch (_) {
      // Optional field
    }
  }

  Future<void> _pickScreenshots() async {
    final picker = ImagePicker();
    final files = await picker.pickMultiImage(imageQuality: 85);
    if (files.isEmpty || !mounted) return;
    setState(() => _pickedImages.addAll(files));
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty || _descCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Issue title and description are required.'),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _uploadProgress = 0;
    });

    try {
      final attachments = <Map<String, dynamic>>[];
      for (var i = 0; i < _pickedImages.length; i++) {
        final file = _pickedImages[i];
        final form = FormData.fromMap({
          'file': await MultipartFile.fromFile(file.path, filename: file.name),
        });
        final uploadRes = await ref.read(dioProvider).post<Object?>(
          '/hrm/projects/attachments',
          data: form,
          onSendProgress: (sent, total) {
            if (total > 0 && mounted) {
              setState(() {
                _uploadProgress = (i + (sent / total)) / _pickedImages.length;
              });
            }
          },
        );
        final data = _issueUnwrap(uploadRes.data);
        attachments.add({
          'key': data['key'] ?? data['url'],
          'url': data['url'] ?? data['key'],
          'fileName': data['fileName'] ?? file.name,
          'mimeType': data['mimeType'] ?? 'image/jpeg',
          'fileSize': data['fileSize'],
        });
      }

      await ref.read(dioProvider).post<Object?>(
        '/hrm/projects/issues',
        data: {
          'projectId': widget.projectId,
          'relatedTaskId': widget.taskId,
          'title': _titleCtrl.text.trim(),
          'description': _descCtrl.text.trim(),
          'issueType': _issueType,
          'priority': _priority,
          'severity': _priority,
          if (_stepsCtrl.text.trim().isNotEmpty)
            'reproductionSteps': _stepsCtrl.text.trim(),
          if (_expectedCtrl.text.trim().isNotEmpty)
            'expectedResult': _expectedCtrl.text.trim(),
          if (_actualCtrl.text.trim().isNotEmpty)
            'actualResult': _actualCtrl.text.trim(),
          if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
          if (_assignedToId != null) 'assignedToId': _assignedToId,
          if (attachments.isNotEmpty) 'attachmentsJson': attachments,
        },
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Issue reported successfully.')),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_issueErr(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Report Issue / Bug',
                    style: AppTypography.inter(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Remix.close_line),
                    onPressed: _submitting ? null : () => Navigator.pop(context, false),
                  ),
                ],
              ),
              Text(
                'Linked to Completed Task #${widget.taskId}',
                style: AppTypography.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Issue Title *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _issueType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Issue Type',
                        border: OutlineInputBorder(),
                      ),
                      items: _issueTypes
                          .map(
                            (t) => DropdownMenuItem(
                              value: t.$1,
                              child: Text(t.$2, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _issueType = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _priority,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'LOW', child: Text('Low')),
                        DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
                        DropdownMenuItem(value: 'HIGH', child: Text('High')),
                        DropdownMenuItem(value: 'CRITICAL', child: Text('Critical')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _priority = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_developers.isNotEmpty) ...[
                DropdownButtonFormField<int?>(
                  initialValue: _assignedToId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Assign To Developer (Optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Unassigned'),
                    ),
                    ..._developers.map((d) {
                      final id = (d['id'] as num).toInt();
                      final name =
                          '${d['firstName'] ?? ''} ${d['lastName'] ?? ''}'.trim();
                      return DropdownMenuItem<int?>(
                        value: id,
                        child: Text(
                          name.isEmpty ? 'Employee #$id' : name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: (v) => setState(() => _assignedToId = v),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _stepsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Steps to Reproduce (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _expectedCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Expected Result',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _actualCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Actual Result',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Additional Notes (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _submitting ? null : _pickScreenshots,
                    icon: const Icon(Remix.image_add_line, size: 16),
                    label: const Text('Attach Screenshots'),
                  ),
                  const SizedBox(width: 10),
                  if (_pickedImages.isNotEmpty)
                    Text(
                      '${_pickedImages.length} selected',
                      style: AppTypography.inter(
                        fontSize: 12,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                ],
              ),
              if (_pickedImages.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pickedImages.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final img = _pickedImages[idx];
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(img.path),
                              width: 76,
                              height: 76,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: GestureDetector(
                              onTap: _submitting
                                  ? null
                                  : () => setState(() => _pickedImages.removeAt(idx)),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.black87,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Remix.close_line,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
              if (_submitting && _pickedImages.isNotEmpty) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: _uploadProgress > 0 ? _uploadProgress : null,
                  color: AppColors.primary,
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Submit Issue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class IssueTrackingSheet extends ConsumerStatefulWidget {
  const IssueTrackingSheet({super.key, required this.issueId});
  final int issueId;

  @override
  ConsumerState<IssueTrackingSheet> createState() => _IssueTrackingSheetState();
}

class _IssueTrackingSheetState extends ConsumerState<IssueTrackingSheet> {
  final _commentCtrl = TextEditingController();
  bool _loading = true;
  bool _sendingComment = false;
  bool _mutated = false;
  String? _error;
  Map<String, dynamic> _issue = const {};
  final Map<String, String> _signedUrls = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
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
          .get<Object?>('/hrm/projects/issues/${widget.issueId}');
      final data = _issueUnwrap(res.data);
      if (!mounted) return;
      setState(() => _issue = data);
      await _resolveAttachments(data['attachmentsJson']);
    } catch (e) {
      if (mounted) setState(() => _error = _issueErr(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resolveAttachments(dynamic raw) async {
    if (raw is! List) return;
    for (final item in raw) {
      if (item is! Map) continue;
      final key = (item['key'] ?? item['url'] ?? '').toString();
      if (key.isEmpty || _signedUrls.containsKey(key)) continue;
      if (key.startsWith('http://') || key.startsWith('https://')) {
        _signedUrls[key] = key;
        continue;
      }
      try {
        final res = await ref.read(dioProvider).get<Object?>(
          '/hrm/projects/attachments/signed-url',
          queryParameters: {'key': key},
        );
        final map = _issueUnwrap(res.data);
        final url = (map['url'] ?? '').toString();
        if (url.isNotEmpty && mounted) {
          setState(() => _signedUrls[key] = url);
        }
      } catch (_) {
        // ignore broken preview
      }
    }
  }

  Future<void> _updateStatus(String status) async {
    try {
      await ref.read(dioProvider).patch<Object?>(
        '/hrm/projects/issues/${widget.issueId}',
        data: {'status': status},
      );
      _mutated = true;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_issueErr(e))));
    }
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sendingComment = true);
    try {
      await ref.read(dioProvider).post<Object?>(
        '/hrm/projects/issues/${widget.issueId}/comments',
        data: {'comment': text},
      );
      _commentCtrl.clear();
      _mutated = true;
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_issueErr(e))));
    } finally {
      if (mounted) setState(() => _sendingComment = false);
    }
  }

  void _previewFullScreen(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(child: Image.network(url, fit: BoxFit.contain)),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Remix.close_line, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = (_issue['status'] ?? 'OPEN').toString().toUpperCase();
    final priority = (_issue['priority'] ?? 'MEDIUM').toString().toUpperCase();
    final assignee = _issue['assignedTo'] is Map
        ? '${(_issue['assignedTo'] as Map)['firstName'] ?? ''} ${(_issue['assignedTo'] as Map)['lastName'] ?? ''}'
            .trim()
        : 'Unassigned';
    final comments = (_issue['comments'] as List?) ?? const [];
    final attachments = (_issue['attachmentsJson'] as List?) ?? const [];
    final resolutionNotes = (_issue['resolutionNotes'] ?? '').toString();

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _mutated) {
          // handled by caller awaiting sheet
        }
      },
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: _loading
              ? const SizedBox(height: 220, child: Center(child: AppLoader()))
              : _error != null
                  ? AppErrorWidget(message: _error!, onRetry: _load)
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '#${widget.issueId} · ${_issue['title'] ?? 'Issue'}',
                                  style: AppTypography.inter(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              _IssueStatusPill(status: status),
                              IconButton(
                                icon: const Icon(Remix.close_line),
                                onPressed: () => Navigator.pop(context, _mutated),
                              ),
                            ],
                          ),
                          Text(
                            'Priority: $priority • Assignee: ${assignee.isEmpty ? 'Unassigned' : assignee}',
                            style: AppTypography.inter(
                              fontSize: 12,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          if ((_issue['description'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              _issue['description'].toString(),
                              style: AppTypography.inter(
                                fontSize: 13,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                          if (resolutionNotes.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Resolution: $resolutionNotes',
                                style: AppTypography.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF166534),
                                ),
                              ),
                            ),
                          ],
                          if (attachments.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Screenshots',
                              style: AppTypography.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 76,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: attachments.length,
                                separatorBuilder: (_, _) => const SizedBox(width: 8),
                                itemBuilder: (_, idx) {
                                  final att = attachments[idx];
                                  final key = att is Map
                                      ? (att['key'] ?? att['url'] ?? '').toString()
                                      : '';
                                  final url = _signedUrls[key];
                                  return GestureDetector(
                                    onTap: url != null
                                        ? () => _previewFullScreen(url)
                                        : null,
                                    child: Container(
                                      width: 76,
                                      height: 76,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppColors.border),
                                      ),
                                      child: url != null
                                          ? ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: Image.network(
                                                url,
                                                fit: BoxFit.cover,
                                              ),
                                            )
                                          : const Icon(Remix.image_line),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (status != 'CLOSED')
                                FilledButton.icon(
                                  onPressed: () => _updateStatus('CLOSED'),
                                  icon: const Icon(Remix.check_double_line, size: 15),
                                  label: const Text('Verify & Close'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF16A34A),
                                  ),
                                ),
                              if (status == 'FIXED' ||
                                  status == 'READY_FOR_TESTING' ||
                                  status == 'CLOSED')
                                OutlinedButton.icon(
                                  onPressed: () => _updateStatus('REOPENED'),
                                  icon: const Icon(Remix.refresh_line, size: 15),
                                  label: const Text('Reopen'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Comments (${comments.length})',
                            style: AppTypography.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...comments.map((c) {
                            final author = (c['authorName'] ?? 'User').toString();
                            final text = (c['comment'] ?? '').toString();
                            final ts = c['createdAt']?.toString();
                            final time = ts != null && DateTime.tryParse(ts) != null
                                ? DateFormat('dd MMM, hh:mm a')
                                    .format(DateTime.parse(ts).toLocal())
                                : '';
                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        author,
                                        style: AppTypography.inter(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        time,
                                        style: AppTypography.inter(
                                          fontSize: 10.5,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    text,
                                    style: AppTypography.inter(fontSize: 12.5),
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _commentCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Add a comment...',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: _sendingComment ? null : _postComment,
                                style: IconButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                ),
                                icon: _sendingComment
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Remix.send_plane_fill, size: 17),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
        ),
      ),
    );
  }
}

class _MiniCountChip extends StatelessWidget {
  const _MiniCountChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count',
              style: AppTypography.inter(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: AppTypography.inter(
                fontSize: 10.5,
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

class _IssueStatusPill extends StatelessWidget {
  const _IssueStatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'FIXED' || 'CLOSED' || 'RESOLVED' => (
          const Color(0xFFDCFCE7),
          const Color(0xFF166534)
        ),
      'IN_PROGRESS' || 'ASSIGNED' => (
          const Color(0xFFDBEAFE),
          const Color(0xFF1D4ED8)
        ),
      'READY_FOR_TESTING' => (
          const Color(0xFFFEF3C7),
          const Color(0xFFB45309)
        ),
      _ => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: AppTypography.inter(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
