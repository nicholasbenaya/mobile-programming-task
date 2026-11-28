import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Non-color-only map pin pairing icon, short checkpoint code, and semantic border/fill.
class CheckpointMapMarker extends StatelessWidget {
  const CheckpointMapMarker({
    super.key,
    required this.checkpoint,
    required this.status,
    required this.onTap,
  });

  final Checkpoint checkpoint;
  final CheckpointVisualStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final (foreground, background) = switch (status) {
      CheckpointVisualStatus.verified => (
        tokens.statusVerified,
        tokens.statusVerifiedTint,
      ),
      CheckpointVisualStatus.activeWindow => (
        tokens.statusFlagged,
        tokens.statusFlaggedTint,
      ),
      CheckpointVisualStatus.missed => (
        tokens.statusEmergencyText,
        tokens.statusEmergencyTint,
      ),
      CheckpointVisualStatus.upcoming => (
        tokens.brandPrimary,
        tokens.surface,
      ),
      CheckpointVisualStatus.inactive => (
        tokens.statusOffline,
        tokens.statusOfflineTint,
      ),
    };

    return Semantics(
      button: true,
      label: '${checkpoint.code} ${checkpoint.name}, ${status.labelId}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
          child: Container(
            constraints: const BoxConstraints(
              minWidth: CivicTokens.minCompactTapTarget,
              minHeight: CivicTokens.minCompactTapTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
              border: Border.all(color: foreground, width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(status.icon, size: 16, color: foreground),
                Text(
                  checkpoint.code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.forensicMono.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Top operational strip displaying real verification progress, GPS lock status, and Admin add mode.
class MapTopStatusBar extends StatelessWidget {
  const MapTopStatusBar({
    super.key,
    required this.activeCount,
    required this.verifiedCount,
    required this.locationAsync,
    required this.onRetryLocation,
    this.isAdminPlacing = false,
    this.onCancelAdminPlacing,
  });

  final int activeCount;
  final int verifiedCount;
  final AsyncValueLikeLocation locationAsync;
  final VoidCallback onRetryLocation;
  final bool isAdminPlacing;
  final VoidCallback? onCancelAdminPlacing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface,
            border: Border(bottom: BorderSide(color: tokens.borderHairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CivicTokens.spaceLg,
              vertical: CivicTokens.spaceSm,
            ),
            child: Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                StatusBadge.custom(
                  label: activeCount == 0
                      ? 'Belum ada pos aktif'
                      : '$verifiedCount/$activeCount Pos Terverifikasi',
                  icon: Icons.verified_outlined,
                  tone: activeCount > 0 && verifiedCount == activeCount
                      ? StatusTone.verified
                      : StatusTone.offline,
                  compact: true,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
                  onTap: onRetryLocation,
                  child: StatusBadge.custom(
                    label: locationAsync.label,
                    icon: locationAsync.icon,
                    tone: locationAsync.tone,
                    compact: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isAdminPlacing)
          DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.statusFlaggedTint,
              border: Border(
                bottom: BorderSide(
                  color: tokens.statusFlagged.withValues(alpha: 0.4),
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: CivicTokens.spaceLg,
                vertical: CivicTokens.spaceSm,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.touch_app_outlined,
                    size: 18,
                    color: tokens.statusFlagged,
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: Text(
                      'Ketuk titik di peta untuk menempatkan pos patroli baru.',
                      style: textTheme.labelSmall?.copyWith(
                        color: tokens.statusFlagged,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onCancelAdminPlacing,
                    child: const Text('Batal'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// View model representing GPS status pill text/icon/tone.
class AsyncValueLikeLocation {
  const AsyncValueLikeLocation({
    required this.label,
    required this.icon,
    required this.tone,
  });

  final String label;
  final IconData icon;
  final StatusTone tone;
}

/// Scrollable checkpoint list used in the bottom tray (phone) and side inspector (tablet/desktop).
class CheckpointListPanel extends StatelessWidget {
  const CheckpointListPanel({
    super.key,
    required this.checkpoints,
    required this.summaryById,
    required this.role,
    required this.onSelectCheckpoint,
    this.userLocation,
    this.onAddCheckpoint,
  });

  final List<Checkpoint> checkpoints;
  final Map<String, CheckpointPatrolSummary> summaryById;
  final SiteRole role;
  final ValueChanged<Checkpoint> onSelectCheckpoint;
  final LocationReading? userLocation;
  final VoidCallback? onAddCheckpoint;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    if (checkpoints.isEmpty) {
      return EmptyStateView(
        title: 'Belum ada titik patroli',
        description: role == SiteRole.admin
            ? 'Tambahkan pos patroli pertama di peta untuk mulai mencetak kode QR.'
            : 'Admin Wilayah belum menambahkan titik pos patroli di wilayah ini.',
        icon: Icons.add_location_alt_outlined,
        actionLabel: role == SiteRole.admin ? 'Tambah Pos Patroli' : null,
        onAction: role == SiteRole.admin ? onAddCheckpoint : null,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(CivicTokens.spaceMd),
      itemCount: checkpoints.length,
      separatorBuilder: (_, _) => const SizedBox(height: CivicTokens.spaceSm),
      itemBuilder: (context, index) {
        final cp = checkpoints[index];
        final summary = summaryById[cp.id];
        final status = resolveCheckpointVisualStatus(
          checkpoint: cp,
          summary: summary,
        );
        final distanceMeters = userLocation == null
            ? null
            : HaversineCalculator.distanceMeters(
                lat1: userLocation!.latitude,
                lng1: userLocation!.longitude,
                lat2: cp.latitude,
                lng2: cp.longitude,
              );

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            onTap: () => onSelectCheckpoint(cp),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              cp.code,
                              style: tokens.forensicMono.copyWith(
                                fontWeight: FontWeight.w700,
                                color: tokens.brandPrimary,
                              ),
                            ),
                            if (distanceMeters != null) ...[
                              const SizedBox(width: CivicTokens.spaceSm),
                              Text(
                                '${distanceMeters.toStringAsFixed(0)} m',
                                style: tokens.forensicMono.copyWith(
                                  color: tokens.inkSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          cp.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  StatusBadge.custom(
                    label: status.labelId,
                    icon: status.icon,
                    tone: status.badgeTone,
                    compact: true,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
