import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/presentation/shared/evidence_photo_viewer.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';

/// V3 incident report card displaying reporter evidence photo and staff resolution evidence block.
class IncidentReportCard extends ConsumerWidget {
  const IncidentReportCard({
    super.key,
    required this.report,
    required this.viewerRole,
    required this.onTriage,
  });

  final IncidentReport report;
  final SiteRole viewerRole;
  final VoidCallback onTriage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final reporterLabel = formatIncidentReporterLabel(
      report,
      viewerRole: viewerRole,
    );
    final reporterPhotoPath = report.photoPath.trim();
    final resolutionNote = report.resolutionNote?.trim() ?? '';
    final resolutionPhotoPath = report.resolutionPhotoPath?.trim() ?? '';
    final hasFollowUp =
        resolutionNote.isNotEmpty || resolutionPhotoPath.isNotEmpty;
    final officerName = (report.handledByName?.trim().isNotEmpty ?? false)
        ? report.handledByName!.trim()
        : 'Petugas';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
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
                      Text(report.title, style: textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            report.category.icon,
                            size: 14,
                            color: tokens.inkSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${report.category.labelId} · $reporterLabel',
                              style: textTheme.bodySmall?.copyWith(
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
                  label: report.status.labelId,
                  icon: report.status.icon,
                  tone: report.status.tone,
                  compact: true,
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            Text(report.description, style: textTheme.bodyMedium),
            if (reporterPhotoPath.isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              EvidencePhotoPreview(
                signedUrlAsync: ref.watch(
                  reportEvidenceSignedUrlProvider(reporterPhotoPath),
                ),
                title: 'Foto Laporan: ${report.title}',
                caption: report.description,
                onRetry: () => ref.invalidate(
                  reportEvidenceSignedUrlProvider(reporterPhotoPath),
                ),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceSm),
            ForensicStrip(
              entries: [
                ForensicEntry(
                  label: 'Dilaporkan',
                  value: formatForensicWibDateTime(report.createdAt),
                  icon: Icons.schedule_outlined,
                ),
                ForensicEntry(
                  label: 'Koordinat',
                  value: ForensicStrip.formatCoordinates(
                    report.latitude,
                    report.longitude,
                  ),
                  icon: Icons.location_on_outlined,
                ),
              ],
            ),
            if (hasFollowUp) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_outlined,
                            size: 16,
                            color: tokens.statusVerified,
                          ),
                          const SizedBox(width: CivicTokens.spaceXs),
                          Expanded(
                            child: Text(
                              'Bukti Penyelesaian Petugas',
                              style: textTheme.titleSmall?.copyWith(
                                color: tokens.inkPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: CivicTokens.spaceXs),
                      Text(
                        'Petugas: $officerName',
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.inkSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (report.resolvedAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Selesai: ${formatForensicWibDateTime(report.resolvedAt!)}',
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                      if (resolutionNote.isNotEmpty) ...[
                        const SizedBox(height: CivicTokens.spaceXs),
                        Text(
                          resolutionNote,
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.inkPrimary,
                          ),
                        ),
                      ],
                      if (resolutionPhotoPath.isNotEmpty) ...[
                        const SizedBox(height: CivicTokens.spaceSm),
                        EvidencePhotoPreview(
                          signedUrlAsync: ref.watch(
                            reportEvidenceSignedUrlProvider(
                              resolutionPhotoPath,
                            ),
                          ),
                          title: 'Bukti Penyelesaian Petugas',
                          caption: resolutionNote.isNotEmpty
                              ? resolutionNote
                              : 'Penanganan oleh $officerName',
                          onRetry: () => ref.invalidate(
                            reportEvidenceSignedUrlProvider(
                              resolutionPhotoPath,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (viewerRole.isStaff) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              OutlinedButton.icon(
                onPressed: onTriage,
                icon: const Icon(Icons.rule_outlined, size: 18),
                label: const Text('Tindak Lanjuti'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
