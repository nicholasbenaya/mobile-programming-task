import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/presentation/reports/incident_triage_sheet.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';

/// V3 site-wide Laporan Lingkungan list with anti-duplicate visibility,
/// 5+1 categories, anonymous reporter masking, and Staff triage.
class IncidentReportListView extends ConsumerStatefulWidget {
  const IncidentReportListView({
    super.key,
    required this.site,
    required this.role,
    this.photoPicker,
  });

  final Site site;
  final SiteRole role;
  final ReportPhotoPicker? photoPicker;

  @override
  ConsumerState<IncidentReportListView> createState() =>
      _IncidentReportListViewState();
}

class _IncidentReportListViewState
    extends ConsumerState<IncidentReportListView> {
  IncidentStatus? _selectedStatus;
  IncidentCategory? _selectedCategory;

  ReportQueryKey get _queryKey => ReportQueryKey(
    siteId: widget.site.id,
    status: _selectedStatus,
    category: _selectedCategory,
  );

  Future<void> _openCreateForm() async {
    final created = await showModalBottomSheet<IncidentReport>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => IncidentReportFormSheet(
        site: widget.site,
        photoPicker: widget.photoPicker,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Laporan lingkungan berhasil dikirim.')),
      );
    }
  }

  Future<void> _openTriage(IncidentReport report) async {
    final updated = await showModalBottomSheet<IncidentReport>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => IncidentTriageSheet(report: report),
    );
    if (updated != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Status laporan diperbarui menjadi ${updated.status.labelId}.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final reportsAsync = ref.watch(incidentReportsProvider(_queryKey));
    final hasFilters = _selectedStatus != null || _selectedCategory != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            CivicTokens.spaceLg,
            CivicTokens.spaceSm,
            CivicTokens.spaceLg,
            CivicTokens.spaceSm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: CivicTokens.spaceMd,
                    vertical: CivicTokens.spaceSm,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 16,
                        color: tokens.inkSecondary,
                      ),
                      const SizedBox(width: CivicTokens.spaceSm),
                      Expanded(
                        child: Text(
                          'Laporan lingkungan terlihat bersama di wilayah agar masalah serupa tidak dilaporkan berulang.',
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Semua'),
                      selected: _selectedStatus == null,
                      onSelected: (_) => setState(() => _selectedStatus = null),
                    ),
                    const SizedBox(width: CivicTokens.spaceSm),
                    for (final status in IncidentStatus.values) ...[
                      ChoiceChip(
                        label: Text(status.labelId),
                        selected: _selectedStatus == status,
                        onSelected: (_) =>
                            setState(() => _selectedStatus = status),
                      ),
                      const SizedBox(width: CivicTokens.spaceSm),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<IncidentCategory?>(
                      initialValue: _selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Kategori',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<IncidentCategory?>(
                          value: null,
                          child: Text('Semua Kategori'),
                        ),
                        for (final cat in v3IncidentCategories)
                          DropdownMenuItem<IncidentCategory?>(
                            value: cat,
                            child: Text(
                              cat.labelId,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedCategory = v),
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  FilledButton.icon(
                    onPressed: _openCreateForm,
                    icon: const Icon(Icons.add_comment_outlined, size: 18),
                    label: const Text('Buat Laporan'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: reportsAsync.when(
            loading: () => const LoadingStateView(
              message: 'Memuat daftar laporan lingkungan wilayah...',
            ),
            error: (error, _) => ErrorStateView.fromFailure(
              AppFailure.fromException(error),
              title: 'Gagal memuat laporan lingkungan',
              onRetry: () => ref.invalidate(incidentReportsProvider(_queryKey)),
            ),
            data: (reports) {
              if (reports.isEmpty) {
                return EmptyStateView(
                  title: 'Belum ada laporan lingkungan',
                  description: hasFilters
                      ? 'Tidak ada laporan yang cocok dengan filter status atau kategori saat ini.'
                      : 'Laporkan gangguan lampu, saluran air, ketertiban, atau kebersihan di wilayah Anda.',
                  icon: Icons.assignment_outlined,
                  actionLabel: hasFilters ? 'Reset Filter' : 'Buat Laporan',
                  onAction: hasFilters
                      ? () => setState(() {
                          _selectedStatus = null;
                          _selectedCategory = null;
                        })
                      : _openCreateForm,
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  CivicTokens.spaceLg,
                  CivicTokens.spaceXs,
                  CivicTokens.spaceLg,
                  CivicTokens.space2xl,
                ),
                itemCount: reports.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: CivicTokens.spaceMd),
                itemBuilder: (context, index) {
                  final item = reports[index];
                  final reporterLabel = formatIncidentReporterLabel(
                    item,
                    viewerRole: widget.role,
                  );
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.surfaceElevated,
                      borderRadius: BorderRadius.circular(
                        CivicTokens.radiusCard,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(CivicTokens.spaceLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          item.category.icon,
                                          size: 14,
                                          color: tokens.inkSecondary,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            '${item.category.labelId} · $reporterLabel',
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                                  color: tokens.inkSecondary,
                                                ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: CivicTokens.spaceSm),
                              StatusBadge.custom(
                                label: item.status.labelId,
                                icon: item.status.icon,
                                tone: item.status.tone,
                                compact: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: CivicTokens.spaceSm),
                          Text(item.description, style: textTheme.bodyMedium),
                          const SizedBox(height: CivicTokens.spaceSm),
                          ForensicStrip(
                            entries: [
                              ForensicEntry(
                                label: 'Dilaporkan',
                                value: formatForensicWibDateTime(
                                  item.createdAt,
                                ),
                                icon: Icons.schedule_outlined,
                              ),
                              ForensicEntry(
                                label: 'Koordinat',
                                value: ForensicStrip.formatCoordinates(
                                  item.latitude,
                                  item.longitude,
                                ),
                                icon: Icons.location_on_outlined,
                              ),
                            ],
                          ),
                          if (item.resolutionNote != null &&
                              item.resolutionNote!.trim().isNotEmpty) ...[
                            const SizedBox(height: CivicTokens.spaceSm),
                            Text(
                              'Tindak lanjut (${item.handledByName ?? 'Petugas'}): ${item.resolutionNote}',
                              style: textTheme.bodySmall?.copyWith(
                                color: tokens.statusVerified,
                              ),
                            ),
                          ],
                          if (widget.role.isStaff) ...[
                            const SizedBox(height: CivicTokens.spaceMd),
                            OutlinedButton.icon(
                              onPressed: () => _openTriage(item),
                              icon: const Icon(Icons.rule_outlined, size: 18),
                              label: const Text('Tindak Lanjuti'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
