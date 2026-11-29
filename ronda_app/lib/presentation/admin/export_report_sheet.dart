import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/providers/compliance_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Admin bottom sheet for choosing a reporting month and exporting CSV or PDF via OS share sheet.
class ExportReportSheet extends ConsumerStatefulWidget {
  const ExportReportSheet({
    super.key,
    required this.siteId,
    required this.siteName,
    required this.initialYear,
    required this.initialMonth,
  });

  final String siteId;
  final String siteName;
  final int initialYear;
  final int initialMonth;

  @override
  ConsumerState<ExportReportSheet> createState() => _ExportReportSheetState();
}

class _ExportReportSheetState extends ConsumerState<ExportReportSheet> {
  late int _year;
  late int _month;
  bool _isExportingCsv = false;
  bool _isExportingPdf = false;
  String? _errorMessage;

  bool get _isBusy => _isExportingCsv || _isExportingPdf;

  @override
  void initState() {
    super.initState();
    _year = widget.initialYear;
    _month = widget.initialMonth;
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
      _errorMessage = null;
    });
  }

  Future<void> _export({required bool isPdf}) async {
    setState(() {
      _isExportingPdf = isPdf;
      _isExportingCsv = !isPdf;
      _errorMessage = null;
    });
    try {
      final controller = ref.read(complianceExportControllerProvider.notifier);
      final file = isPdf
          ? await controller.exportPdf(
              siteId: widget.siteId,
              siteName: widget.siteName,
              year: _year,
              month: _month,
            )
          : await controller.exportCsv(
              siteId: widget.siteId,
              siteName: widget.siteName,
              year: _year,
              month: _month,
            );
      if (!mounted) return;
      Navigator.of(context).pop(file.fileName);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) {
        setState(() {
          _isExportingCsv = false;
          _isExportingPdf = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final periodLabel = formatIndonesianMonthYear(DateTime(_year, _month, 1));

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
            Text('Ekspor Rekap Bulanan', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Pilih bulan laporan untuk membagikan data patroli ${widget.siteName} dalam format CSV atau PDF.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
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
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CivicTokens.spaceSm,
                  vertical: CivicTokens.spaceXs,
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Bulan sebelumnya',
                      onPressed: _isBusy ? null : () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        periodLabel,
                        textAlign: TextAlign.center,
                        style: textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bulan berikutnya',
                      onPressed: _isBusy ? null : () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceLg),
            FilledButton.icon(
              onPressed: _isBusy ? null : () => _export(isPdf: true),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(
                _isExportingPdf
                    ? 'Menyiapkan Laporan PDF...'
                    : 'Ekspor Ringkasan PDF',
              ),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : () => _export(isPdf: false),
              icon: const Icon(Icons.table_view_outlined),
              label: Text(
                _isExportingCsv
                    ? 'Menyiapkan Data CSV...'
                    : 'Ekspor CSV Check-In',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
