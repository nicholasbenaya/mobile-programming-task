import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Wide (`>= 840 dp`) V3.4 2-pane split view: Sortable `Tabel Audit Patroli` + live Forensic Inspector.
class AdminAuditSplitWorkspace extends StatelessWidget {
  const AdminAuditSplitWorkspace({
    super.key,
    required this.siteId,
    required this.items,
    required this.selectedCheckin,
    required this.sortColumn,
    required this.sortAscending,
    required this.onToggleSort,
    required this.onSelectCheckin,
    required this.onReviewUpdated,
    this.evidenceImageBuilder,
  });

  final String siteId;
  final List<PatrolCheckin> items;
  final PatrolCheckin selectedCheckin;
  final AuditSortColumn sortColumn;
  final bool sortAscending;
  final ValueChanged<AuditSortColumn> onToggleSort;
  final ValueChanged<PatrolCheckin> onSelectCheckin;
  final ValueChanged<PatrolCheckin> onReviewUpdated;
  final EvidenceImageBuilder? evidenceImageBuilder;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              CivicTokens.spaceLg,
              CivicTokens.spaceMd,
              CivicTokens.spaceMd,
              CivicTokens.spaceLg,
            ),
            child: Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ColoredBox(
                    color: tokens.surfaceSubtle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CivicTokens.spaceMd,
                        vertical: CivicTokens.spaceSm,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: _SortHeaderCell(
                              label: AuditSortColumn.checkpoint.labelId,
                              active: sortColumn == AuditSortColumn.checkpoint,
                              ascending: sortAscending,
                              onTap: () =>
                                  onToggleSort(AuditSortColumn.checkpoint),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: _SortHeaderCell(
                              label: AuditSortColumn.officer.labelId,
                              active: sortColumn == AuditSortColumn.officer,
                              ascending: sortAscending,
                              onTap: () => onToggleSort(AuditSortColumn.officer),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: _SortHeaderCell(
                              label: AuditSortColumn.time.labelId,
                              active: sortColumn == AuditSortColumn.time,
                              ascending: sortAscending,
                              onTap: () => onToggleSort(AuditSortColumn.time),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: _SortHeaderCell(
                              label: AuditSortColumn.flag.labelId,
                              active: sortColumn == AuditSortColumn.flag,
                              ascending: sortAscending,
                              onTap: () => onToggleSort(AuditSortColumn.flag),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: CivicTokens.spaceXs),
                      padding: const EdgeInsets.all(CivicTokens.spaceSm),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final isSelected = item.id == selectedCheckin.id;
                        final flagLabel = primaryFlagLabelForCheckin(item);
                        final hasFlags = item.flagReasons.isNotEmpty;

                        return Material(
                          color: isSelected
                              ? tokens.statusFlaggedTint
                              : tokens.canvas,
                          borderRadius: BorderRadius.circular(
                            CivicTokens.radiusControl,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => onSelectCheckin(item),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: CivicTokens.spaceMd,
                                vertical: CivicTokens.spaceMd,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      item.targetDisplayLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      item.officerName ?? 'Petugas Patroli',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall,
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      formatForensicWibTime(
                                        item.capturedAtClient,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.forensicMono.copyWith(
                                        fontSize: 11.5,
                                        color: tokens.inkSecondary,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        StatusBadge(
                                          status: statusBadgeForCheckin(
                                            item.effectiveStatus,
                                          ),
                                          compact: true,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          flagLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            fontSize: 11,
                                            color: hasFlags
                                                ? tokens.statusFlagged
                                                : tokens.statusVerified,
                                          ),
                                        ),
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
                ],
              ),
            ),
          ),
        ),
        Expanded(
          flex: 5,
          child: AdminAuditInspectorPane(
            key: ValueKey<String>(selectedCheckin.id),
            siteId: siteId,
            checkin: selectedCheckin,
            compactTwoColumn: false,
            evidenceImageBuilder: evidenceImageBuilder,
            onReviewUpdated: onReviewUpdated,
          ),
        ),
      ],
    );
  }
}

class _SortHeaderCell extends StatelessWidget {
  const _SortHeaderCell({
    required this.label,
    required this.active,
    required this.ascending,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool ascending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: active ? tokens.inkPrimary : tokens.inkSecondary,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              active ? (ascending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded) : Icons.unfold_more_rounded,
              size: 14,
              color: active ? tokens.accentOperational : tokens.inkSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Mobile (`< 840 dp`) borderless V3 audit row card.
class AuditMobileCard extends StatelessWidget {
  const AuditMobileCard({super.key, required this.checkin, required this.onTap});

  final PatrolCheckin checkin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final title = [
      if (checkin.checkpointCode != null && checkin.checkpointCode!.isNotEmpty) checkin.checkpointCode!,
      checkin.targetDisplayLabel,
    ].join(' · ');
    final flagLabel = primaryFlagLabelForCheckin(checkin);
    final hasFlags = checkin.flagReasons.isNotEmpty;

    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                        Text(title, style: textTheme.titleMedium),
                        Text(checkin.officerName ?? 'Petugas Patroli', style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  StatusBadge(status: statusBadgeForCheckin(checkin.effectiveStatus), compact: true),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              ForensicStrip(
                entries: [
                  ForensicEntry(label: 'Waktu Foto', value: formatForensicWibTime(checkin.capturedAtClient), icon: Icons.schedule_outlined),
                  ForensicEntry(label: 'Jarak', value: '${checkin.distanceMeters.toStringAsFixed(1)} m', icon: Icons.straighten_outlined),
                  ForensicEntry(label: 'Akurasi', value: '${checkin.accuracyMeters.toStringAsFixed(0)} m', icon: Icons.gps_fixed_outlined, isAlert: checkin.accuracyMeters > 35.0),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Text(
                'Kendala: $flagLabel',
                style: textTheme.bodySmall?.copyWith(color: hasFlags ? tokens.statusFlagged : tokens.statusVerified, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
