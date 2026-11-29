import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/presentation/checkin/manual_review_dialog.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

typedef EvidenceImageBuilder =
    Widget Function(BuildContext context, String signedUrl);

/// Admin evidence inspection & manual override screen (`DESIGN.md` 6.2).
/// Reflows to a 2-column photo+map / forensic+audit layout at >= 600 dp.
class AdminAuditDetailScreen extends ConsumerStatefulWidget {
  const AdminAuditDetailScreen({
    super.key,
    required this.siteId,
    required this.checkin,
    this.evidenceImageBuilder,
  });

  final String siteId;
  final PatrolCheckin checkin;
  final EvidenceImageBuilder? evidenceImageBuilder;

  @override
  ConsumerState<AdminAuditDetailScreen> createState() =>
      _AdminAuditDetailScreenState();
}

class _AdminAuditDetailScreenState
    extends ConsumerState<AdminAuditDetailScreen> {
  late PatrolCheckin _checkin;

  @override
  void initState() {
    super.initState();
    _checkin = widget.checkin;
  }

  String get _checkpointLabel => [
    if (_checkin.checkpointCode != null && _checkin.checkpointCode!.isNotEmpty)
      _checkin.checkpointCode!,
    _checkin.checkpointName ?? 'Pos Patroli',
  ].join(' · ');

  Future<void> _openManualDecision(ManualReviewStatus decision) async {
    final updated = await showDialog<PatrolCheckin>(
      context: context,
      builder: (_) => ManualReviewDialog(
        siteId: widget.siteId,
        checkinId: _checkin.id,
        decision: decision,
        checkpointLabel: _checkpointLabel,
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _checkin = updated);
    final isApproved = decision == ManualReviewStatus.manualApproved;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isApproved
              ? 'Check-in disetujui secara manual dan tercatat pada log audit.'
              : 'Check-in ditolak secara manual dan tercatat pada log audit.',
        ),
      ),
    );
  }

  Widget _buildEvidencePhoto(BuildContext context, CivicTokens tokens) {
    final signedUrlAsync = ref.watch(evidenceSignedUrlProvider(_checkin.photoPath));
    final textTheme = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 240,
        child: Stack(
          fit: StackFit.expand,
          children: [
            signedUrlAsync.when(
              loading: () => const LoadingStateView(message: 'Memuat foto bukti check-in...'),
              error: (error, _) => ErrorStateView.fromFailure(
                AppFailure.fromException(error),
                title: 'Foto bukti gagal dimuat',
                onRetry: () => ref.invalidate(evidenceSignedUrlProvider(_checkin.photoPath)),
              ),
              data: (url) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: widget.evidenceImageBuilder != null
                    ? widget.evidenceImageBuilder!(context, url)
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(Icons.broken_image_outlined, size: 36, color: tokens.inkSecondary),
                        ),
                      ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                child: ColoredBox(
                  color: tokens.photoScrim,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CivicTokens.spaceMd,
                      vertical: CivicTokens.spaceSm,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            _checkpointLabel,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: CivicTokens.spaceSm),
                        Text(
                          formatForensicWibTime(_checkin.capturedAtClient),
                          style: tokens.forensicMono.copyWith(color: Colors.white, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpatialMiniMap(BuildContext context, CivicTokens tokens, Checkpoint? checkpoint) {
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final officerPoint = LatLng(_checkin.latitude, _checkin.longitude);
    final checkpointPoint = checkpoint != null ? LatLng(checkpoint.latitude, checkpoint.longitude) : officerPoint;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Perbandingan Spasial Pos vs GPS Petugas', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceSm),
            ClipRRect(
              borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
              child: SizedBox(
                height: 190,
                child: ColoredBox(
                  color: tokens.surfaceSubtle,
                  child: FlutterMap(
                    options: MapOptions(initialCenter: checkpointPoint, initialZoom: 17),
                    children: [
                      if (enableTiles)
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'id.rondadigital.ronda_app',
                        ),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: checkpointPoint,
                            radius: (checkpoint?.radiusMeters ?? 30).toDouble(),
                            useRadiusInMeter: true,
                            color: tokens.statusVerified.withValues(alpha: 0.14),
                            borderColor: tokens.statusVerified,
                            borderStrokeWidth: 2,
                          ),
                          CircleMarker(
                            point: officerPoint,
                            radius: _checkin.accuracyMeters.clamp(5, 100),
                            useRadiusInMeter: true,
                            color: tokens.accentFill.withValues(alpha: 0.16),
                            borderColor: tokens.accentOperational,
                            borderStrokeWidth: 1.5,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: checkpointPoint,
                            width: 34,
                            height: 34,
                            child: Icon(Icons.flag_circle_rounded, color: tokens.statusVerified, size: 30),
                          ),
                          Marker(
                            point: officerPoint,
                            width: 22,
                            height: 22,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: tokens.accentFill,
                                shape: BoxShape.circle,
                                border: Border.all(color: tokens.inkPrimary, width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForensicAndAuditColumn(BuildContext context, CivicTokens tokens) {
    final textTheme = Theme.of(context).textTheme;
    final logsAsync = ref.watch(checkinAuditLogsProvider(_checkin.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ForensicStrip(
          title: 'Tabel Metadata Forensik',
          layout: ForensicStripLayout.table,
          entries: buildForensicEntriesForCheckin(_checkin),
        ),
        if (_checkin.flagReasons.isNotEmpty) ...[
          const SizedBox(height: CivicTokens.spaceMd),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Alasan Flag Otomatis', style: textTheme.titleMedium),
                  const SizedBox(height: CivicTokens.spaceSm),
                  for (final reason in _checkin.flagReasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '- ${reason.labelId}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: reason.isHardFail ? tokens.statusEmergencyText : tokens.statusFlagged,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: CivicTokens.spaceMd),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Riwayat Log Audit', style: textTheme.titleMedium),
                const SizedBox(height: CivicTokens.spaceSm),
                logsAsync.when(
                  loading: () => const LoadingStateView(message: 'Memuat riwayat audit...'),
                  error: (error, _) => ErrorStateView.fromFailure(
                    AppFailure.fromException(error),
                    onRetry: () => ref.invalidate(checkinAuditLogsProvider(_checkin.id)),
                  ),
                  data: (logs) => logs.isEmpty
                      ? Text('Belum ada catatan log audit tambahan.', style: textTheme.bodyMedium)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final log in logs) ...[
                              Text(
                                '${log.action.labelId} · ${log.actorName ?? 'Sistem Otomatis'}',
                                style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                formatForensicWibDateTime(log.createdAt),
                                style: tokens.forensicMono.copyWith(fontSize: 11.5, color: tokens.inkSecondary),
                              ),
                              Text(log.note, style: textTheme.bodyMedium),
                              const SizedBox(height: CivicTokens.spaceSm),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final checkpoints = ref
        .watch(siteCheckpointsProvider((siteId: widget.siteId, activeOnly: false)))
        .asData
        ?.value;
    Checkpoint? matchedCheckpoint;
    for (final cp in checkpoints ?? const <Checkpoint>[]) {
      if (cp.id == _checkin.checkpointId) {
        matchedCheckpoint = cp;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_checkpointLabel, overflow: TextOverflow.ellipsis),
            Text(_checkin.officerName ?? 'Petugas Patroli', style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: CivicTokens.spaceMd),
            child: Center(
              child: StatusBadge(status: statusBadgeForCheckin(_checkin.effectiveStatus), compact: true),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final visual = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildEvidencePhoto(context, tokens),
              const SizedBox(height: CivicTokens.spaceMd),
              _buildSpatialMiniMap(context, tokens, matchedCheckpoint),
            ],
          );
          final meta = _buildForensicAndAuditColumn(context, tokens);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(CivicTokens.spaceLg),
            child: constraints.maxWidth >= 600
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Expanded(child: visual), const SizedBox(width: CivicTokens.spaceLg), Expanded(child: meta)],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [visual, const SizedBox(height: CivicTokens.spaceMd), meta],
                  ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface,
            border: Border(top: BorderSide(color: tokens.borderHairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceMd),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openManualDecision(ManualReviewStatus.manualRejected),
                    icon: Icon(Icons.cancel_outlined, color: tokens.statusEmergencyText),
                    label: Text('Tolak Manual', style: TextStyle(color: tokens.statusEmergencyText)),
                  ),
                ),
                const SizedBox(width: CivicTokens.spaceMd),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openManualDecision(ManualReviewStatus.manualApproved),
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('Setujui Manual'),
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
