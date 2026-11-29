import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Bottom sheet displaying checkpoint status, live Haversine distance, and role-scoped actions.
class CheckpointDetailSheet extends StatelessWidget {
  const CheckpointDetailSheet({
    super.key,
    required this.checkpoint,
    required this.role,
    required this.visualStatus,
    this.summary,
    this.userLocation,
    this.onFocusMap,
    this.onStartCheckin,
    this.onOpenQrPoster,
    this.onOpenAudit,
    this.onEditCheckpoint,
    this.onDeactivateCheckpoint,
  });

  final Checkpoint checkpoint;
  final SiteRole role;
  final CheckpointVisualStatus visualStatus;
  final CheckpointPatrolSummary? summary;
  final LocationReading? userLocation;
  final VoidCallback? onFocusMap;
  final VoidCallback? onStartCheckin;
  final VoidCallback? onOpenQrPoster;
  final VoidCallback? onOpenAudit;
  final VoidCallback? onEditCheckpoint;
  final VoidCallback? onDeactivateCheckpoint;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    double? distanceMeters;
    bool? withinRadius;
    if (userLocation != null) {
      distanceMeters = HaversineCalculator.distanceMeters(
        lat1: userLocation!.latitude,
        lng1: userLocation!.longitude,
        lat2: checkpoint.latitude,
        lng2: checkpoint.longitude,
      );
      withinRadius = HaversineCalculator.isWithinGeofence(
        distanceMeters: distanceMeters,
        radiusMeters: checkpoint.radiusMeters,
      );
    }

    final forensicEntries = <ForensicEntry>[
      ForensicEntry(
        label: 'Kode Pos',
        value: checkpoint.code,
        icon: Icons.tag_outlined,
      ),
      ForensicEntry(
        label: 'Koordinat',
        value: ForensicStrip.formatCoordinates(
          checkpoint.latitude,
          checkpoint.longitude,
        ),
        icon: Icons.my_location_outlined,
      ),
      ForensicEntry(
        label: 'Radius Geofence',
        value: '${checkpoint.radiusMeters} m',
        icon: Icons.radar_outlined,
      ),
      if (distanceMeters != null)
        ForensicEntry(
          label: 'Jarak Anda',
          value:
              '${distanceMeters.toStringAsFixed(1)} m (${withinRadius! ? 'Dalam Radius' : 'Luar Radius'})',
          icon: Icons.straighten_outlined,
          isAlert: !withinRadius,
        ),
      if (checkpoint.targetTimeLocal != null &&
          checkpoint.targetTimeLocal!.trim().isNotEmpty)
        ForensicEntry(
          label: 'Target Scan',
          value: '${checkpoint.targetTimeLocal} WIB',
          icon: Icons.schedule_outlined,
        ),
      if (role == SiteRole.admin)
        ForensicEntry(
          label: 'Versi QR',
          value: 'v${checkpoint.qrTokenVersion}',
          icon: Icons.qr_code_2_outlined,
        ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(checkpoint.name, style: textTheme.titleLarge),
                      const SizedBox(height: CivicTokens.spaceXs),
                      StatusBadge.custom(
                        label: visualStatus.labelId,
                        icon: visualStatus.icon,
                        tone: visualStatus.badgeTone,
                        compact: true,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup detail pos',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (checkpoint.description.trim().isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Text(checkpoint.description, style: textTheme.bodyMedium),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            ForensicStrip(entries: forensicEntries),
            const SizedBox(height: CivicTokens.spaceMd),
            Text(
              summary != null && summary!.verifiedCount > 0
                  ? 'Terverifikasi ${summary!.verifiedCount} kali dalam 24 jam terakhir.'
                  : 'Belum ada check-in terverifikasi dalam 24 jam terakhir.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: CivicTokens.spaceXl),
            if (role == SiteRole.admin) ...[
              FilledButton.icon(
                onPressed: onOpenQrPoster,
                icon: const Icon(Icons.qr_code_2_outlined),
                label: const Text('Cetak / Ekspor Poster QR'),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: onOpenAudit ??
                    () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(
                        MaterialPageRoute<void>(
                          builder: (_) => AdminAuditListScreen(
                            siteId: checkpoint.siteId,
                            initialPreset: AuditFilterPreset.all,
                            initialCheckpointId: checkpoint.id,
                            initialCheckpointLabel:
                                '${checkpoint.code} · ${checkpoint.name}',
                            showAppBar: true,
                          ),
                        ),
                      );
                    },
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Lihat Bukti & Audit'),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onEditCheckpoint,
                      icon: const Icon(Icons.edit_location_alt_outlined),
                      label: const Text('Edit Pos'),
                    ),
                  ),
                  if (checkpoint.isActive && onDeactivateCheckpoint != null) ...[
                    const SizedBox(width: CivicTokens.spaceSm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onDeactivateCheckpoint,
                        icon: Icon(
                          Icons.block_rounded,
                          color: tokens.statusEmergencyText,
                        ),
                        label: Text(
                          'Nonaktifkan',
                          style: TextStyle(color: tokens.statusEmergencyText),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ] else if (role == SiteRole.officer) ...[
              if (withinRadius == false) ...[
                Text(
                  'Anda berada di luar radius pos. Check-in tetap bisa dikirim namun akan ditandai untuk tinjauan Admin.',
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.statusFlagged,
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
              ],
              FilledButton.icon(
                onPressed: onStartCheckin,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Scan QR & Ambil Foto'),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: onFocusMap,
                icon: const Icon(Icons.center_focus_strong_outlined),
                label: const Text('Pusatkan Peta ke Pos'),
              ),
            ] else ...[
              OutlinedButton.icon(
                onPressed: onFocusMap,
                icon: const Icon(Icons.center_focus_strong_outlined),
                label: const Text('Pusatkan Peta ke Pos'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
