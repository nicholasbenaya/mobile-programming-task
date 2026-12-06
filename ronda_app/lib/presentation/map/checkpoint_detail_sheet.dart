import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Borderless V3 bottom sheet displaying checkpoint status, live distance, and role-scoped actions.
class CheckpointDetailSheet extends StatelessWidget {
  const CheckpointDetailSheet({
    super.key,
    required this.checkpoint,
    required this.role,
    required this.visualStatus,
    this.summary,
    this.userLocation,
    this.verifiedInCurrentRound = false,
    this.verifiedByCurrentUser = false,
    this.shiftLockNotice,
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
  final bool verifiedInCurrentRound;
  final bool verifiedByCurrentUser;
  final String? shiftLockNotice;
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
    final statusLabel = collectiveCheckpointStatusLabel(
      visualStatus,
      role: role,
      verifiedInCurrentRound: verifiedInCurrentRound,
      verifiedByCurrentUser: verifiedByCurrentUser,
    );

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
                        label: statusLabel,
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
            Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Wrap(
                  spacing: CivicTokens.spaceMd,
                  runSpacing: CivicTokens.spaceSm,
                  children: [
                    _InfoChip(label: 'Kode Pos', value: checkpoint.code),
                    _InfoChip(
                      label: 'Radius',
                      value: '${checkpoint.radiusMeters} m',
                    ),
                    if (distanceMeters != null)
                      _InfoChip(
                        label: 'Jarak Anda',
                        value:
                            '${distanceMeters.toStringAsFixed(1)} m (${withinRadius! ? 'Dalam Radius' : 'Luar Radius'})',
                        isAlert: !withinRadius,
                      ),
                    if (role == SiteRole.admin)
                      _InfoChip(
                        label: 'Versi Stiker QR',
                        value: 'v${checkpoint.qrTokenVersion}',
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            Text(
              summary != null && summary!.verifiedCount > 0
                  ? 'Terverifikasi ${summary!.verifiedCount} kali dalam 24 jam terakhir.'
                  : 'Belum ada pemeriksaan terverifikasi dalam 24 jam terakhir.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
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
                onPressed:
                    onOpenAudit ??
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
                  if (checkpoint.isActive &&
                      onDeactivateCheckpoint != null) ...[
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
              if (onStartCheckin != null) ...[
                if (withinRadius == false) ...[
                  Text(
                    'Anda berada di luar radius pos. Pemeriksaan tetap bisa dikirim namun akan ditandai untuk tinjauan pengurus.',
                    style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged),
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                ],
                FilledButton.icon(
                  onPressed: onStartCheckin,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Pindai QR & Ambil Foto'),
                ),
              ] else
                _ShiftClosedNoticeBox(
                  message: shiftLockNotice ?? 'Akses check-in pos ditutup di luar jam shift aktif.',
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

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.label,
    required this.value,
    this.isAlert = false,
  });

  final String label;
  final String value;
  final bool isAlert;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: textTheme.labelSmall?.copyWith(color: tokens.inkSecondary)),
        Text(
          value,
          style: textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: isAlert ? tokens.statusFlagged : tokens.inkPrimary,
          ),
        ),
      ],
    );
  }
}

class _ShiftClosedNoticeBox extends StatelessWidget {
  const _ShiftClosedNoticeBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    return DecoratedBox(
      decoration: BoxDecoration(color: tokens.surfaceSubtle, borderRadius: BorderRadius.circular(CivicTokens.radiusControl)),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceMd),
        child: Row(
          children: [
            Icon(Icons.lock_clock_outlined, size: 18, color: tokens.inkSecondary),
            const SizedBox(width: CivicTokens.spaceSm),
            Expanded(child: Text(message, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tokens.inkSecondary))),
          ],
        ),
      ),
    );
  }
}

/// Staff-only bottom sheet for approved Empty House priority pins on the V3 map.
class EmptyHousePrioritySheet extends StatelessWidget {
  const EmptyHousePrioritySheet({
    super.key,
    required this.watch,
    required this.role,
    this.onStartPhotoCheckin,
    this.shiftLockNotice,
  });

  final EmptyHouseWatch watch;
  final SiteRole role;
  final VoidCallback? onStartPhotoCheckin;
  final String? shiftLockNotice;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(CivicTokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Prioritas Rumah Kosong', style: textTheme.titleLarge),
          const SizedBox(height: CivicTokens.spaceXs),
          Text(watch.houseLabel, style: textTheme.titleMedium),
          Text('Periode: ${formatIndonesianDate(watch.startDate)} - ${formatIndonesianDate(watch.endDate)}', style: textTheme.bodyMedium),
          Text('Kontak Darurat: ${watch.emergencyContact}', style: textTheme.bodyMedium),
          if (watch.notes.trim().isNotEmpty) Text('Catatan: ${watch.notes}', style: textTheme.bodyMedium),
          const SizedBox(height: CivicTokens.spaceLg),
          if (role == SiteRole.officer && onStartPhotoCheckin != null) ...[
            FilledButton.icon(onPressed: onStartPhotoCheckin, icon: const Icon(Icons.camera_alt_outlined), label: const Text('Ambil Foto Pemeriksaan Rumah')),
            const SizedBox(height: CivicTokens.spaceSm),
          ] else if (role == SiteRole.officer) ...[
            _ShiftClosedNoticeBox(message: shiftLockNotice ?? 'Pemeriksaan foto rumah kosong hanya tersedia saat shift aktif.'),
            const SizedBox(height: CivicTokens.spaceSm),
          ],
          OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup')),
        ],
      ),
    );
  }
}
