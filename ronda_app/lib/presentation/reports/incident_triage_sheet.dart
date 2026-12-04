import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/providers/report_providers.dart';

/// V3 Admin/Officer bottom sheet to triage a Laporan Lingkungan
/// (Diproses, Selesai, Ditolak) with mandatory handling notes for closure.
class IncidentTriageSheet extends ConsumerStatefulWidget {
  const IncidentTriageSheet({super.key, required this.report});

  final IncidentReport report;

  @override
  ConsumerState<IncidentTriageSheet> createState() =>
      _IncidentTriageSheetState();
}

class _IncidentTriageSheetState extends ConsumerState<IncidentTriageSheet> {
  final _noteCtrl = TextEditingController();
  late IncidentStatus _selectedStatus;
  bool _isSubmitting = false;
  String? _errorMessage;

  static const List<IncidentStatus> _triageStatuses = <IncidentStatus>[
    IncidentStatus.inProgress,
    IncidentStatus.resolved,
    IncidentStatus.rejected,
  ];

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.report.status == IncidentStatus.open
        ? IncidentStatus.inProgress
        : widget.report.status;
    _noteCtrl.text = widget.report.resolutionNote ?? '';
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final trimmed = _noteCtrl.text.trim();
    if ((_selectedStatus == IncidentStatus.resolved ||
            _selectedStatus == IncidentStatus.rejected) &&
        trimmed.length < 5) {
      setState(
        () => _errorMessage =
            'Tuliskan catatan tindak lanjut minimal 5 karakter untuk status ini.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final updated = await ref
          .read(reportActionControllerProvider.notifier)
          .updateReportStatus(
            reportId: widget.report.id,
            status: _selectedStatus,
            resolutionNote: trimmed.isEmpty ? null : trimmed,
          );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        MediaQuery.viewInsetsOf(context).bottom + CivicTokens.spaceSection,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tindak Lanjut Laporan', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              widget.report.title,
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceSm),
                  child: Text(
                    _errorMessage!,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.statusEmergencyText,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              children: [
                for (final status in _triageStatuses)
                  ChoiceChip(
                    avatar: Icon(status.icon, size: 16),
                    label: Text(status.labelId),
                    selected: _selectedStatus == status,
                    onSelected: _isSubmitting
                        ? null
                        : (_) => setState(() => _selectedStatus = status),
                  ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            TextField(
              controller: _noteCtrl,
              enabled: !_isSubmitting,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Catatan Penanganan',
                hintText:
                    'Contoh: Petugas telah memeriksa dan mengganti lampu PJU',
              ),
            ),
            const SizedBox(height: CivicTokens.spaceXl),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: const Icon(Icons.save_outlined),
              label: Text(
                _isSubmitting ? 'Menyimpan...' : 'Simpan Tindak Lanjut',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
