import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Non-color-only V3 map pin pairing icon, checkpoint code, and semantic fill.
class CheckpointMapMarker extends StatelessWidget {
  const CheckpointMapMarker({super.key, required this.checkpoint, required this.status, required this.onTap});

  final Checkpoint checkpoint;
  final CheckpointVisualStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final (fg, bg) = switch (status) {
      CheckpointVisualStatus.verified => (tokens.statusVerified, tokens.statusVerifiedTint),
      CheckpointVisualStatus.activeWindow => (tokens.statusFlagged, tokens.statusFlaggedTint),
      CheckpointVisualStatus.missed => (tokens.statusEmergencyText, tokens.statusEmergencyTint),
      CheckpointVisualStatus.upcoming => (tokens.brandPrimary, tokens.surface),
      CheckpointVisualStatus.inactive => (tokens.statusOffline, tokens.statusOfflineTint),
    };

    return Semantics(
      button: true,
      label: '${checkpoint.code} ${checkpoint.name}, ${status.labelId}',
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: CivicTokens.minCompactTapTarget, minHeight: CivicTokens.minCompactTapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(status.icon, size: 16, color: fg),
                  Text(
                    checkpoint.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Borderless V3 top operational bar displaying progress, GPS status, and Hybrid Admin placement.
class MapTopStatusBar extends StatelessWidget {
  const MapTopStatusBar({
    super.key,
    required this.activeCount,
    required this.verifiedCount,
    required this.locationAsync,
    required this.onRetryLocation,
    this.isAdminPlacing = false,
    this.onCancelAdminPlacing,
    this.onUseMyLocation,
    this.summaryLabelOverride,
  });

  final int activeCount;
  final int verifiedCount;
  final AsyncValueLikeLocation locationAsync;
  final VoidCallback onRetryLocation;
  final bool isAdminPlacing;
  final VoidCallback? onCancelAdminPlacing;
  final VoidCallback? onUseMyLocation;
  final String? summaryLabelOverride;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final progressLabel =
        summaryLabelOverride ??
        (activeCount == 0 ? 'Belum ada pos aktif' : '$verifiedCount/$activeCount Pos Terverifikasi');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ColoredBox(
          color: tokens.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceSm),
            child: Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                StatusBadge.custom(
                  label: progressLabel,
                  icon: Icons.verified_outlined,
                  tone: activeCount > 0 && verifiedCount == activeCount ? StatusTone.verified : StatusTone.offline,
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
          ColoredBox(
            color: tokens.statusFlaggedTint,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceSm),
              child: Row(
                children: [
                  Icon(Icons.touch_app_outlined, size: 18, color: tokens.statusFlagged),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: Text(
                      'Ketuk titik di peta atau pakai lokasi Anda untuk menambah pos.',
                      style: textTheme.labelSmall?.copyWith(color: tokens.statusFlagged, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (onUseMyLocation != null)
                    TextButton(onPressed: onUseMyLocation, child: const Text('Lokasi Saya')),
                  TextButton(onPressed: onCancelAdminPlacing, child: const Text('Batal')),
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
  const AsyncValueLikeLocation({required this.label, required this.icon, required this.tone});

  final String label;
  final IconData icon;
  final StatusTone tone;
}

/// Aggregate read-only summary card for Active Resident map tab (no checkpoint coordinates).
class ResidentRoundSummaryCard extends StatelessWidget {
  const ResidentRoundSummaryCard({
    super.key,
    required this.roundLabel,
    required this.verifiedCount,
    required this.totalActiveCount,
    this.ownEmptyHouse,
  });

  final String roundLabel;
  final int verifiedCount;
  final int totalActiveCount;
  final EmptyHouseWatch? ownEmptyHouse;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(CivicTokens.spaceLg),
      child: Material(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Ringkasan Ronde $roundLabel', style: textTheme.titleMedium),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                totalActiveCount == 0
                    ? 'Wilayah ini belum memiliki titik patroli aktif.'
                    : '$verifiedCount dari $totalActiveCount titik patroli terpantau aman dalam 24 jam terakhir.',
                style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
              ),
              if (ownEmptyHouse != null) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                StatusBadge.custom(
                  label: 'Rumah Saya Dipantau: ${ownEmptyHouse!.houseLabel}',
                  icon: Icons.cottage_outlined,
                  tone: StatusTone.verified,
                  compact: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Borderless V3 checkpoint & approved empty-house priority list tray for Officer/Admin.
class CheckpointListPanel extends StatelessWidget {
  const CheckpointListPanel({
    super.key,
    required this.checkpoints,
    required this.summaryById,
    required this.role,
    required this.onSelectCheckpoint,
    this.userLocation,
    this.onAddCheckpoint,
    this.roundVerifiedCheckpointIds = const <String>{},
    this.roundVerifiedByCurrentUserIds = const <String>{},
    this.activeEmptyHouses = const <EmptyHouseWatch>[],
    this.onSelectEmptyHouse,
  });

  final List<Checkpoint> checkpoints;
  final Map<String, CheckpointPatrolSummary> summaryById;
  final SiteRole role;
  final ValueChanged<Checkpoint> onSelectCheckpoint;
  final LocationReading? userLocation;
  final VoidCallback? onAddCheckpoint;
  final Set<String> roundVerifiedCheckpointIds;
  final Set<String> roundVerifiedByCurrentUserIds;
  final List<EmptyHouseWatch> activeEmptyHouses;
  final ValueChanged<EmptyHouseWatch>? onSelectEmptyHouse;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    if (checkpoints.isEmpty && activeEmptyHouses.isEmpty) {
      return EmptyStateView(
        title: 'Belum ada titik patroli',
        description: role == SiteRole.admin
            ? 'Tambahkan pos patroli pertama di peta untuk mulai mencetak kode QR.'
            : 'Pengurus wilayah belum menambahkan titik pos patroli di wilayah ini.',
        icon: Icons.add_location_alt_outlined,
        actionLabel: role == SiteRole.admin ? 'Tambah Pos Patroli' : null,
        onAction: role == SiteRole.admin ? onAddCheckpoint : null,
      );
    }

    return ListView(
      padding: const EdgeInsets.all(CivicTokens.spaceMd),
      children: [
        for (final cp in checkpoints) ...[
          _buildCheckpointTile(tokens, textTheme, cp),
          const SizedBox(height: CivicTokens.spaceSm),
        ],
        if (role.isStaff && activeEmptyHouses.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: CivicTokens.spaceXs, bottom: CivicTokens.spaceSm),
            child: Text('Prioritas Rumah Kosong (${activeEmptyHouses.length})', style: textTheme.titleMedium),
          ),
          for (final watch in activeEmptyHouses) ...[
            Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.home_work_outlined, color: Color(0xFF7C3AED)),
                title: Text(watch.houseLabel),
                subtitle: const Text('Titik prioritas cek foto tanpa QR'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onSelectEmptyHouse == null ? null : () => onSelectEmptyHouse!(watch),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
          ],
        ],
      ],
    );
  }

  Widget _buildCheckpointTile(CivicTokens tokens, TextTheme textTheme, Checkpoint cp) {
    final verifiedInRound = roundVerifiedCheckpointIds.contains(cp.id);
    final status = resolveCheckpointVisualStatus(checkpoint: cp, summary: summaryById[cp.id], isVerifiedInCurrentRound: verifiedInRound);
    final statusLabel = collectiveCheckpointStatusLabel(status, role: role, verifiedInCurrentRound: verifiedInRound, verifiedByCurrentUser: roundVerifiedByCurrentUserIds.contains(cp.id));
    final distanceMeters = userLocation == null
        ? null
        : HaversineCalculator.distanceMeters(
            lat1: userLocation!.latitude,
            lng1: userLocation!.longitude,
            lat2: cp.latitude,
            lng2: cp.longitude,
          );

    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onSelectCheckpoint(cp),
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceMd),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: CivicTokens.spaceSm,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(cp.code, style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: tokens.brandPrimary)),
                        if (distanceMeters != null)
                          Text('${distanceMeters.toStringAsFixed(0)} m', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(cp.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.titleMedium),
                  ],
                ),
              ),
              const SizedBox(width: CivicTokens.spaceSm),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 168),
                  child: StatusBadge.custom(label: statusLabel, icon: status.icon, tone: status.badgeTone, compact: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
