import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_company_admin/core/network/api_client.dart';
import 'package:quickboom_company_admin/core/theme/app_colors.dart';
import 'package:quickboom_company_admin/core/utils/app_toast.dart';
import 'package:quickboom_company_admin/roles/employee/services/employee_api_service.dart';

class AdminHrmReportsView extends ConsumerStatefulWidget {
  const AdminHrmReportsView({super.key});

  @override
  ConsumerState<AdminHrmReportsView> createState() => _AdminHrmReportsViewState();
}

class _AdminHrmReportsViewState extends ConsumerState<AdminHrmReportsView> {
  late int _selectedYear;
  late int _selectedMonth;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _dashboard;

  final List<String> _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedYear = now.year;
    _selectedMonth = now.month;
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(employeeApiServiceProvider).getAdminHrmDashboard(
        year: _selectedYear,
        month: _selectedMonth,
      );
      if (mounted) {
        setState(() {
          _dashboard = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Unable to load HRM reports dashboard.';
          _loading = false;
        });
      }
    }
  }

  String _formatCur(dynamic amount) {
    if (amount == null) return '—';
    final num val = (amount is num) ? amount : (num.tryParse(amount?.toString() ?? '0') ?? 0);
    final parts = val.toStringAsFixed(0);
    return '₹${parts.replaceAllMapped(RegExp(r'(\d+?)(?=(\d\d)+(\d)(?!\d))'), (m) => '${m[1]},')}';
  }

  Future<void> _downloadReport(int reportId, String title) async {
    AppToast.info(context, 'Downloading $title...');
    try {
      final apiClient = ref.read(apiClientProvider);
      final url = await ref.read(employeeApiServiceProvider).getAdminReportDownloadUrl(reportId);
      List<int>? bytes;

      if (url.isNotEmpty) {
        bytes = await apiClient.downloadFileBytes(
          url,
          documentType: 'HRM_REPORT',
          documentId: reportId.toString(),
        );
      }

      if (bytes == null || bytes.isEmpty) {
        bytes = await apiClient.downloadFileBytes(
          '/admin/hrm/reports/download/$reportId',
          documentType: 'HRM_REPORT',
          documentId: reportId.toString(),
        );
      }

      if (bytes.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final safeName = '${title.replaceAll(RegExp(r'[\\/:*?"<>| ]'), '_')}.pdf';
        final file = File('${dir.path}/$safeName');
        await file.writeAsBytes(bytes);
        await OpenFilex.open(file.path);
        if (mounted) {
          AppToast.success(context, '$title downloaded successfully.', title: 'Downloaded');
        }
      } else {
        if (mounted) AppToast.error(context, 'File is not available.');
      }
    } catch (e) {
      if (mounted) AppToast.error(context, 'Download failed. Please try again.');
    }
  }

  Future<void> _retryDelivery(int deliveryId, String channel) async {
    try {
      AppToast.info(context, 'Retrying $channel delivery...');
      await ref.read(employeeApiServiceProvider).retryAdminReportDelivery(deliveryId);
      if (mounted) {
        AppToast.success(context, '$channel delivery retry queued.', title: 'Queued');
        _loadDashboard();
      }
    } catch (e) {
      if (mounted) AppToast.error(context, 'Failed to retry delivery.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = (_dashboard?['rows'] as List?)?.map((r) => Map<String, dynamic>.from(r as Map)).toList() ?? [];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Automated Reports & Salary',
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        leading: const BackButton(color: AppColors.textPrimary),
        actions: [
          IconButton(
            onPressed: _loadDashboard,
            icon: const Icon(Remix.refresh_line, color: AppColors.textPrimary),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadDashboard,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Period Selector
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Remix.calendar_2_line, size: 20, color: AppColors.primary),
                      const SizedBox(width: 10),
                      Text(
                        'Period:',
                        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                      const Spacer(),
                      DropdownButton<int>(
                        value: _selectedMonth,
                        underline: const SizedBox(),
                        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        items: List.generate(12, (index) {
                          return DropdownMenuItem(value: index + 1, child: Text(_months[index]));
                        }),
                        onChanged: (val) {
                          if (val != null && val != _selectedMonth) {
                            setState(() => _selectedMonth = val);
                            _loadDashboard();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<int>(
                        value: _selectedYear,
                        underline: const SizedBox(),
                        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        items: [2025, 2026, 2027].map((y) {
                          return DropdownMenuItem(value: y, child: Text('$y'));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null && val != _selectedYear) {
                            setState(() => _selectedYear = val);
                            _loadDashboard();
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (_loading)
                  const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
                else if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                    child: Text(_error!, style: GoogleFonts.outfit(color: Colors.red.shade800)),
                  )
                else ...[
                  // Summary Metrics Grid
                  Row(
                    children: [
                      _card('Employees', '${_dashboard?['totalEmployees'] ?? 0}', const Color(0xFF0F172A)),
                      const SizedBox(width: 8),
                      _card('Generated', '${_dashboard?['reportsGenerated'] ?? 0}', const Color(0xFF10B981)),
                      const SizedBox(width: 8),
                      _card('Pending', '${_dashboard?['reportsPending'] ?? 0}', const Color(0xFFF59E0B)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _card('Email Sent', '${_dashboard?['emailDelivered'] ?? 0}', const Color(0xFF3B82F6)),
                      const SizedBox(width: 8),
                      _card('WhatsApp Sent', '${_dashboard?['whatsappDelivered'] ?? 0}', const Color(0xFF10B981)),
                      const SizedBox(width: 8),
                      _card('Failed', '${_dashboard?['failedDeliveries'] ?? 0}', const Color(0xFFEF4444)),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Employee Report Rows
                  Text(
                    'Employee Summaries & Deliveries (${rows.length})',
                    style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 10),

                  if (rows.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: Text('No employees found for this reporting period.', style: GoogleFonts.outfit(color: const Color(0xFF64748B))),
                    )
                  else
                    ...rows.map((row) {
                      final isProvisional = row['isProvisional'] == true;
                      final netPayable = row['netPayable'];
                      final emailDeliveryId = row['emailDeliveryId'];
                      final waDeliveryId = row['whatsappDeliveryId'];

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      row['employeeName'] ?? 'Employee',
                                      style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                    ),
                                    Text(
                                      '${row['employeeCode']} · ${row['department']}',
                                      style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _formatCur(netPayable),
                                      style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF163A2E)),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isProvisional ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        isProvisional ? 'PROVISIONAL' : 'FINALIZED',
                                        style: GoogleFonts.outfit(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: isProvisional ? const Color(0xFFB45309) : const Color(0xFF15803D),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Divider(height: 1),
                            const SizedBox(height: 10),

                            // Delivery Badges
                            Row(
                              children: [
                                _deliveryTag('Email', row['emailStatus']),
                                const SizedBox(width: 8),
                                _deliveryTag('WhatsApp', row['whatsappStatus']),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Action Buttons
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (row['salaryReportId'] != null)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => _downloadReport(row['salaryReportId'], 'Salary_Summary_${row['employeeCode']}'),
                                    icon: const Icon(Remix.file_pdf_line, size: 14),
                                    label: Text('Salary PDF', style: GoogleFonts.outfit(fontSize: 11)),
                                  ),
                                if (row['attendanceReportId'] != null)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => _downloadReport(row['attendanceReportId'], 'Attendance_${row['employeeCode']}'),
                                    icon: const Icon(Remix.calendar_check_line, size: 14),
                                    label: Text('Attendance PDF', style: GoogleFonts.outfit(fontSize: 11)),
                                  ),
                                if (row['leaveReportId'] != null)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => _downloadReport(row['leaveReportId'], 'Leave_Balance_${row['employeeCode']}'),
                                    icon: const Icon(Remix.file_list_3_line, size: 14),
                                    label: Text('Leave PDF', style: GoogleFonts.outfit(fontSize: 11)),
                                  ),
                                if (row['emailStatus'] == 'FAILED' && emailDeliveryId != null)
                                  FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: Colors.red.shade50,
                                      foregroundColor: Colors.red.shade700,
                                    ),
                                    onPressed: () => _retryDelivery(emailDeliveryId as int, 'Email'),
                                    child: Text('Retry Email', style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                                if (row['whatsappStatus'] == 'FAILED' && waDeliveryId != null)
                                  FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: Colors.red.shade50,
                                      foregroundColor: Colors.red.shade700,
                                    ),
                                    onPressed: () => _retryDelivery(waDeliveryId as int, 'WhatsApp'),
                                    child: Text('Retry WhatsApp', style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(String title, String count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Text(title, style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF64748B)), maxLines: 1),
            const SizedBox(height: 4),
            Text(count, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _deliveryTag(String channel, dynamic status) {
    final s = (status?.toString() ?? 'PENDING').toUpperCase();
    final isDone = ['SENT', 'DELIVERED', 'READ'].contains(s);
    final isFail = s == 'FAILED';

    final bg = isDone ? const Color(0xFFDCFCE7) : isFail ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7);
    final fg = isDone ? const Color(0xFF15803D) : isFail ? const Color(0xFFB91C1C) : const Color(0xFFB45309);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        '$channel: $s',
        style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }
}
