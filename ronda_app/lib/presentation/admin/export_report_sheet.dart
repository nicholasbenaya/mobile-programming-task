import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/providers/compliance_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Borderless V3 Admin export sheet supporting both Bulanan and On-Demand CSV/PDF reports.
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
  CompliancePeriodPreset _preset = CompliancePeriodPreset.monthly;
  late int _year;
  late int _month;
  DateTimeRange? _customRange;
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

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange:
          _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
      helpText: 'Pilih Rentang Tanggal Laporan',
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _errorMessage = null;
      });
    }
  }

  CompliancePeriodRange _resolvePeriodRange() {
    final nowUtc = DateTime.now().toUtc();
    const wib = Duration(hours: 7);
    return switch (_preset) {
      CompliancePeriodPreset.monthly => CompliancePeriodRange.monthly(
        year: _year,
        month: _month,
      ),
      CompliancePeriodPreset.today => CompliancePeriodRange.today(
        nowUtc: nowUtc,
      ),
      CompliancePeriodPreset.activeShift => () {
        final local = nowUtc.add(wib);
        final shiftDay = local.hour < 6
            ? DateTime.utc(local.year, local.month, local.day - 1, 22)
            : DateTime.utc(local.year, local.month, local.day, 22);
        return CompliancePeriodRange.custom(
          startUtc: shiftDay.subtract(wib),
          endUtcExclusive: shiftDay.add(const Duration(hours: 8)).subtract(wib),
          label: 'Shift Malam Ini (22:00 - 06:00 WIB)',
          preset: CompliancePeriodPreset.activeShift,
        );
      }(),
      CompliancePeriodPreset.custom => () {
        final range =
            _customRange ??
            DateTimeRange(
              start: DateTime.now().subtract(const Duration(days: 6)),
              end: DateTime.now(),
            );
        final startLocal = DateTime.utc(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        final endExclusiveLocal = DateTime.utc(
          range.end.year,
          range.end.month,
          range.end.day + 1,
        );
        return CompliancePeriodRange.custom(
          startUtc: startLocal.subtract(wib),
          endUtcExclusive: endExclusiveLocal.subtract(wib),
          label:
              '${formatIndonesianDate(range.start)} - ${formatIndonesianDate(range.end)}',
        );
      }(),
    };
  }

  Future<void> _export({required bool isPdf}) async {
    setState(() {
      _isExportingPdf = isPdf;
      _isExportingCsv = !isPdf;
      _errorMessage = null;
    });
    try {
      final period = _resolvePeriodRange();
      final controller = ref.read(complianceExportControllerProvider.notifier);
      final file = isPdf
          ? await controller.exportPdfForPeriod(
              siteId: widget.siteId,
              siteName: widget.siteName,
              period: period,
            )
          : await controller.exportCsvForPeriod(
              siteId: widget.siteId,
              siteName: widget.siteName,
              period: period,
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
    final monthLabel = formatIndonesianMonthYear(DateTime(_year, _month, 1));
    final customLabel = _customRange == null
        ? 'Pilih Rentang Tanggal'
        : '${formatIndonesianDate(_customRange!.start)} - ${formatIndonesianDate(_customRange!.end)}';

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
            Text('Ekspor Laporan Patroli', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Pilih rekap bulanan atau ekspor seketika untuk ${widget.siteName} dalam format PDF atau CSV.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              children: [
                ChoiceChip(
                  label: const Text('Bulanan'),
                  selected: _preset == CompliancePeriodPreset.monthly,
                  onSelected: _isBusy
                      ? null
                      : (_) => setState(
                          () => _preset = CompliancePeriodPreset.monthly,
                        ),
                ),
                ChoiceChip(
                  label: const Text('Hari Ini'),
                  selected: _preset == CompliancePeriodPreset.today,
                  onSelected: _isBusy
                      ? null
                      : (_) => setState(
                          () => _preset = CompliancePeriodPreset.today,
                        ),
                ),
                ChoiceChip(
                  label: const Text('Shift Malam Ini'),
                  selected: _preset == CompliancePeriodPreset.activeShift,
                  onSelected: _isBusy
                      ? null
                      : (_) => setState(
                          () => _preset = CompliancePeriodPreset.activeShift,
                        ),
                ),
                ChoiceChip(
                  label: const Text('Rentang Tanggal Khusus'),
                  selected: _preset == CompliancePeriodPreset.custom,
                  onSelected: _isBusy
                      ? null
                      : (_) => setState(
                          () => _preset = CompliancePeriodPreset.custom,
                        ),
                ),
              ],
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Material(
                color: tokens.statusEmergencyTint,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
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
            if (_preset == CompliancePeriodPreset.monthly)
              Material(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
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
                          monthLabel,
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
              )
            else if (_preset == CompliancePeriodPreset.custom)
              OutlinedButton.icon(
                onPressed: _isBusy ? null : _pickCustomRange,
                icon: const Icon(Icons.date_range_outlined),
                label: Text(customLabel),
              )
            else
              Material(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Text(
                    _preset == CompliancePeriodPreset.today
                        ? 'Mencakup seluruh aktivitas patroli hari ini (00:00 - 23:59 WIB).'
                        : 'Mencakup regu shift malam ini (22:00 - 06:00 WIB).',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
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
