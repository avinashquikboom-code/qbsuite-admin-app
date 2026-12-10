import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';

import 'package:quickboom_company_admin/core/network/api_client.dart';
import 'package:quickboom_company_admin/core/network/api_exception.dart';
import 'package:quickboom_company_admin/core/utils/app_toast.dart';
import 'package:quickboom_company_admin/shared/models/lead_model.dart';

class PlanProposalSection extends ConsumerStatefulWidget {
  final LeadModel lead;
  final VoidCallback? onLeadUpdated;

  const PlanProposalSection({super.key, required this.lead, this.onLeadUpdated});

  @override
  ConsumerState<PlanProposalSection> createState() => _PlanProposalSectionState();
}

class _PlanProposalSectionState extends ConsumerState<PlanProposalSection> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PlanProposalSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lead.id != widget.lead.id) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).get('/leads/${widget.lead.id}/plan-proposals');
      final raw = res.data;
      final map = raw is Map && raw['data'] is Map ? Map<String, dynamic>.from(raw['data'] as Map) : raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _data = map;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is DioException ? ApiException.fromDioException(e).message : e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _post(String path, {Map<String, dynamic>? body}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).post(path, data: body);
      await _load();
      widget.onLeadUpdated?.call();
      if (mounted) AppToast.success(context, 'Plan proposal updated.');
    } catch (e) {
      if (mounted) {
        AppToast.error(
          context,
          e is DioException ? ApiException.fromDioException(e).message : 'Action failed.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _isProposalStage {
    final key = (widget.lead.stage?.key ?? widget.lead.stageName).toUpperCase();
    return key.contains('PROPOSAL');
  }

  @override
  Widget build(BuildContext context) {
    if (!_isProposalStage) return const SizedBox.shrink();

    final workflow = (_data?['workflow'] as Map?)?.cast<String, dynamic>() ?? {};
    final proposals = (_data?['proposals'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final latest = proposals.isNotEmpty ? proposals.first : null;

    return Container(
      width: double.infinity,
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
              const Icon(Remix.file_list_3_line, color: Color(0xFF163A2E)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Plan Proposal',
                  style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF111827)),
                ),
              ),
              if (_loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 10),
          if (_error != null)
            Text(_error!, style: GoogleFonts.outfit(fontSize: 12, color: Colors.red.shade700))
          else ...[
            _infoRow('Preference', workflow['planPreferenceType']?.toString() ?? 'Not set'),
            _infoRow('Requirements', (workflow['customerRequirements'] ?? '—').toString()),
            if (latest != null) ...[
              const SizedBox(height: 8),
              _infoRow('Type', latest['proposalType']?.toString() ?? '—'),
              _infoRow('Plan', latest['planName']?.toString() ?? '—'),
              _infoRow('Price', latest['planPrice'] != null ? '₹${latest['planPrice']}' : '—'),
              _infoRow('Email', latest['emailStatus']?.toString() ?? 'PENDING'),
              _infoRow('WhatsApp', latest['whatsappStatus']?.toString() ?? 'PENDING'),
              _infoRow('Sent', _formatDate(latest['sentAt'])),
            ],
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(onPressed: _busy ? null : _openPreferenceSheet, child: const Text('Set preference')),
              OutlinedButton(onPressed: _busy ? null : _previewDefault, child: const Text('Preview')),
              OutlinedButton(
                onPressed: _busy ? null : () => _post('/leads/${widget.lead.id}/plan-proposals/default/send'),
                child: const Text('Send default'),
              ),
              OutlinedButton(onPressed: _busy ? null : _openCustomSheet, child: const Text('Custom plan')),
              if (latest != null && latest['id'] != null)
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _post('/leads/${widget.lead.id}/plan-proposals/${latest['id']}/resend', body: {'email': true, 'whatsapp': true}),
                  child: const Text('Resend'),
                ),
            ],
          ),
          if (proposals.length > 1) ...[
            const SizedBox(height: 12),
            Text('History', style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            ...proposals.take(5).map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'v${p['version']} • ${p['proposalType']} • ${p['planName']} • Email: ${p['emailStatus']} • WA: ${p['whatsappStatus']}',
                    style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF64748B)),
                  ),
                )),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(label, style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF64748B)))),
          Expanded(child: Text(value, style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  String _formatDate(dynamic value) {
    if (value == null) return '—';
    final text = value.toString();
    if (text.length >= 10) return text.substring(0, 10);
    return text;
  }

  Future<void> _openPreferenceSheet() async {
    final reqCtrl = TextEditingController(text: workflowText('customerRequirements'));
    var type = workflowText('planPreferenceType').isEmpty ? 'DEFAULT' : workflowText('planPreferenceType');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Customer plan preference', style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: type,
              items: const [
                DropdownMenuItem(value: 'DEFAULT', child: Text('Default / standard plan')),
                DropdownMenuItem(value: 'CUSTOM', child: Text('Customized solution')),
              ],
              onChanged: (v) => type = v ?? 'DEFAULT',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reqCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Customer requirements *', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _post('/leads/${widget.lead.id}/plan-proposals/preference', body: {
                  'planPreferenceType': type,
                  'customerRequirements': reqCtrl.text.trim(),
                  'readyToPropose': true,
                });
              },
              child: const Text('Save preference'),
            ),
          ],
        ),
      ),
    );
  }

  String workflowText(String key) {
    final workflow = (_data?['workflow'] as Map?)?.cast<String, dynamic>() ?? {};
    return (workflow[key] ?? '').toString();
  }

  Future<void> _previewDefault() async {
    try {
      final res = await ref.read(apiClientProvider).get('/leads/${widget.lead.id}/plan-proposals/default/preview');
      final raw = res.data;
      final map = raw is Map && raw['data'] is Map ? Map<String, dynamic>.from(raw['data'] as Map) : raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final preview = (map['preview'] as Map?)?.cast<String, dynamic>() ?? {};
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Default plan preview'),
          content: SingleChildScrollView(
            child: Text(
              '${preview['planName'] ?? 'Plan'}\n₹${preview['planPrice'] ?? '—'}\n\nFeatures:\n${(preview['features'] as List?)?.join('\n') ?? '—'}',
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      if (mounted) {
        AppToast.error(context, e is DioException ? ApiException.fromDioException(e).message : 'Preview failed.');
      }
    }
  }

  Future<void> _openCustomSheet() async {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final usersCtrl = TextEditingController();
    final waCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final termsCtrl = TextEditingController();
    final modulesCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Custom plan proposal', style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 10),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Plan name *', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (INR) *', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: modulesCtrl, decoration: const InputDecoration(labelText: 'Modules (comma separated)', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: usersCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Users', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: waCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'WhatsApp limit', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: emailCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Email limit', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: termsCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Terms', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                final price = double.tryParse(priceCtrl.text.trim()) ?? 0;
                if (nameCtrl.text.trim().isEmpty || price <= 0) {
                  AppToast.error(context, 'Plan name and price are required.');
                  return;
                }
                Navigator.pop(ctx);
                await _post('/leads/${widget.lead.id}/plan-proposals/custom', body: {
                  'sendImmediately': true,
                  'config': {
                    'planName': nameCtrl.text.trim(),
                    'customPrice': price,
                    'modules': modulesCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
                    if (usersCtrl.text.trim().isNotEmpty) 'userLimit': int.tryParse(usersCtrl.text.trim()),
                    if (waCtrl.text.trim().isNotEmpty) 'whatsappLimit': int.tryParse(waCtrl.text.trim()),
                    if (emailCtrl.text.trim().isNotEmpty) 'emailLimit': int.tryParse(emailCtrl.text.trim()),
                    if (termsCtrl.text.trim().isNotEmpty) 'terms': termsCtrl.text.trim(),
                  },
                });
              },
              child: const Text('Create & send'),
            ),
          ],
        ),
      ),
    );
  }
}
