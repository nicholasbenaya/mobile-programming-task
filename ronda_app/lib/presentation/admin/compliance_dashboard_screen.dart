import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/presentation/admin/export_report_sheet.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/compliance_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Admin Compliance Dashboard wired strictly to real persisted [ComplianceRepository] metrics.
class ComplianceDashboardScreen extends ConsumerStatefulWidget {
  const ComplianceDashboardScreen({
    super.key,
    required this.siteId,
    required this.siteName,
    this.onOpenAuditQueue,
    this.initialYear,
    this.initialMonth,
  });

  final String siteId;
  final String siteName;
  final VoidCallback? onOpenAuditQueue;
  final int? initialYear;
  final int? initialMonth;

  @override
  ConsumerState<ComplianceDashboardScreen> createState() =>
      _ComplianceDashboardScreenState();
}

class _ComplianceDashboardScreenState
    extends ConsumerState<ComplianceDashboardScreen> {
  late int _year;
  late int _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = widget.initialYear ?? now.year;
    _month = widget.initialMonth ?? now.month;
  }

  CompliancePeriodKey get _periodKey =>
      CompliancePeriodKey(siteId: widget.siteId, year: _year, month: _month);

  void _shiftMonth(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
    });
  }

  Future<void> _openExportSheet() async {
    final exportedName = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ExportReportSheet(
        siteId: widget.siteId,
        siteName: widget.siteName,
        initialYear: _year,
        initialMonth: _month,
      ),
    );
    if (exportedName != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Berkas $exportedName siap dibagikan.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final summaryAsync = ref.watch(monthlyComplianceProvider(_periodKey));
    final periodLabel = formatIndonesianMonthYear(DateTime(_year, _month, 1));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface,
            border: Border(bottom: BorderSide(color: tokens.borderHairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CivicTokens.spaceMd,
              vertical: CivicTokens.spaceSm,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Bulan sebelumnya',
                  onPressed: () => _shiftMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    periodLabel,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Bulan berikutnya',
                  onPressed: () => _shiftMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
                const SizedBox(width: CivicTokens.spaceXs),
                FilledButton.icon(
                  onPressed: _openExportSheet,
                  icon: const Icon(Icons.ios_share_outlined, size: 18),
                  label: const Text('Ekspor'),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: summaryAsync.when(
            loading: () => const LoadingStateView(
              message: 'Memuat ringkasan kepatuhan patroli...',
            ),
            error: (error, _) => ErrorStateView.fromFailure(
              AppFailure.fromException(error),
              title: 'Gagal memuat ringkasan kepatuhan',
              onRetry: () =>
                  ref.invalidate(monthlyComplianceProvider(_periodKey)),
            ),
            data: (summary) {
              if (isComplianceSummaryEmpty(summary)) {
                return EmptyStateView(
                  title: 'Belum ada aktivitas patroli pada $periodLabel',
                  description:
                      'Belum ada shift terjadwal, check-in, laporan, atau kejadian SOS yang tercatat pada bulan ini.',
                  icon: Icons.analytics_outlined,
                  actionLabel: 'Muat Ulang',
                  onAction: () =>
                      ref.invalidate(monthlyComplianceProvider(_periodKey)),
                );
              }
              return _buildMetricsBody(context, summary);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMetricsBody(
    BuildContext context,
    MonthlyComplianceSummary summary,
  ) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final completionRate = summary.shiftCompletionRate;
    final completionText = completionRate == null
        ? 'Belum ada shift'
        : '${(completionRate * 100).round()}%';
    final totalReports =
        summary.openIncidentReports + summary.resolvedIncidentReports;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(monthlyComplianceProvider(_periodKey));
        await ref.read(monthlyComplianceProvider(_periodKey).future);
      },
      child: ListView(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        children: [
          if (summary.pendingAuditCount > 0) ...[
            Card(
              color: tokens.statusFlaggedTint,
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.fact_check_outlined,
                          color: tokens.statusFlagged,
                        ),
                        const SizedBox(width: CivicTokens.spaceSm),
                        Expanded(
                          child: Text(
                            '${summary.pendingAuditCount} check-in menunggu tinjauan manual',
                            style: textTheme.titleMedium?.copyWith(
                              color: tokens.statusFlagged,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (widget.onOpenAuditQueue != null) ...[
                      const SizedBox(height: CivicTokens.spaceSm),
                      FilledButton.icon(
                        onPressed: widget.onOpenAuditQueue,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: const Text('Buka Antrean Audit'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
          ],
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'Kepatuhan Shift',
                  value: completionText,
                  detail:
                      '${summary.completedShifts}/${summary.totalScheduledShifts} shift selesai',
                ),
              ),
              const SizedBox(width: CivicTokens.spaceSm),
              Expanded(
                child: _MetricCard(
                  label: 'Check-In Sah',
                  value: '${summary.verifiedCheckins}',
                  detail:
                      'dari ${summary.totalCheckins} check-in (${summary.manualApprovedOverrides} override)',
                ),
              ),
            ],
          ),
          const SizedBox(height: CivicTokens.spaceSm),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'Audit & Tolak',
                  value: '${summary.flaggedCheckins}',
                  detail:
                      'perlu tinjauan, ${summary.rejectedCheckins} ditolak',
                ),
              ),
              const SizedBox(width: CivicTokens.spaceSm),
              Expanded(
                child: _MetricCard(
                  label: 'Respons SOS',
                  value: formatSosResponseDuration(
                    summary.medianSosResponseSeconds,
                  ),
                  detail:
                      '${summary.totalSosEvents} SOS · ${summary.resolvedIncidentReports}/$totalReports laporan selesai',
                ),
              ),
            ],
          ),
          const SizedBox(height: CivicTokens.spaceLg),
          Text('Rincian Kinerja Petugas', style: textTheme.titleMedium),
          const SizedBox(height: CivicTokens.spaceSm),
          if (summary.officerStats.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Text(
                  'Belum ada rincian aktivitas per petugas pada periode ini.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
            )
          else
            for (final stat in summary.officerStats)
              Card(
                margin: const EdgeInsets.only(bottom: CivicTokens.spaceSm),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(stat.officerName, style: textTheme.titleMedium),
                      const SizedBox(height: CivicTokens.spaceXs),
                      Wrap(
                        spacing: CivicTokens.spaceSm,
                        runSpacing: CivicTokens.spaceXs,
                        children: [
                          StatusBadge.custom(
                            label: '${stat.scheduledShifts} Shift',
                            icon: Icons.calendar_today_outlined,
                            tone: StatusTone.offline,
                            compact: true,
                          ),
                          StatusBadge.custom(
                            label: '${stat.verifiedCheckins} Sah',
                            icon: Icons.check_circle_outline,
                            tone: StatusTone.verified,
                            compact: true,
                          ),
                          if (stat.flaggedCheckins > 0)
                            StatusBadge.custom(
                              label: '${stat.flaggedCheckins} Flag',
                              icon: Icons.warning_amber_rounded,
                              tone: StatusTone.flagged,
                              compact: true,
                            ),
                          if (stat.rejectedCheckins > 0)
                            StatusBadge.custom(
                              label: '${stat.rejectedCheckins} Tolak',
                              icon: Icons.cancel_outlined,
                              tone: StatusTone.rejected,
                              compact: true,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.detail,
  });

  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: textTheme.labelSmall?.copyWith(color: tokens.inkSecondary),
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineMedium,
            ),
            const SizedBox(height: 2),
            Text(
              detail,
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
