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

typedef EvidenceImageBuilder = Widget Function(BuildContext context, String signedUrl);

/// Reusable V3 Forensic Inspector mounted inside [AdminAuditDetailScreen] and wide split view.
class AdminAuditInspectorPane extends ConsumerWidget {
  const AdminAuditInspectorPane({
    super.key,
    required this.siteId,
    required this.checkin,
    required this.onReviewUpdated,
    this.evidenceImageBuilder,
    this.compactTwoColumn = true,
  });

  final String siteId;
  final PatrolCheckin checkin;
  final ValueChanged<PatrolCheckin> onReviewUpdated;
  final EvidenceImageBuilder? evidenceImageBuilder;
  final bool compactTwoColumn;

  String get _targetLabel => [
    if (checkin.checkpointCode != null && checkin.checkpointCode!.isNotEmpty) checkin.checkpointCode!,
    checkin.targetDisplayLabel.isNotEmpty ? checkin.targetDisplayLabel : 'Pos Patroli',
  ].join(' · ');

  Future<void> _openDecision(BuildContext context, ManualReviewStatus decision) async {
    final updated = await showDialog<PatrolCheckin>(
      context: context,
      builder: (_) => ManualReviewDialog(siteId: siteId, checkinId: checkin.id, decision: decision, checkpointLabel: _targetLabel),
    );
    if (!context.mounted || updated == null) return;
    onReviewUpdated(updated);
    final isApproved = decision == ManualReviewStatus.manualApproved;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(isApproved ? 'Pemeriksaan disetujui dan tercatat pada riwayat audit.' : 'Pemeriksaan ditolak dan tercatat pada riwayat audit.')),
    );
  }

  Widget _buildPhotoCard(BuildContext context, WidgetRef ref, CivicTokens tokens) {
    final signedUrlAsync = ref.watch(evidenceSignedUrlProvider(checkin.photoPath));
    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 224,
        child: Stack(
          fit: StackFit.expand,
          children: [
            signedUrlAsync.when(
              loading: () => const LoadingStateView(message: 'Memuat foto bukti pemeriksaan...'),
              error: (error, _) => ErrorStateView.fromFailure(
                AppFailure.fromException(error),
                title: 'Foto bukti gagal dimuat',
                onRetry: () => ref.invalidate(evidenceSignedUrlProvider(checkin.photoPath)),
              ),
              data: (url) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: evidenceImageBuilder != null
                    ? evidenceImageBuilder!(context, url)
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(child: Icon(Icons.broken_image_outlined, size: 36, color: tokens.inkSecondary)),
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
                    padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceMd, vertical: CivicTokens.spaceSm),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            _targetLabel,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: CivicTokens.spaceSm),
                        Text(formatForensicWibTime(checkin.capturedAtClient), style: tokens.forensicMono.copyWith(color: Colors.white, fontSize: 11.5)),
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

  Widget _buildMiniMap(BuildContext context, WidgetRef ref, CivicTokens tokens, Checkpoint? checkpoint) {
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final officerPoint = LatLng(checkin.latitude, checkin.longitude);
    final targetPoint = checkpoint != null ? LatLng(checkpoint.latitude, checkpoint.longitude) : officerPoint;

    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Perbandingan Posisi Pos vs GPS Petugas', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceSm),
            ClipRRect(
              borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
              child: SizedBox(
                height: 170,
                child: ColoredBox(
                  color: tokens.surfaceSubtle,
                  child: FlutterMap(
                    options: MapOptions(initialCenter: targetPoint, initialZoom: 17),
                    children: [
                      if (enableTiles)
                        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'id.rondadigital.ronda_app'),
                      CircleLayer(
                        circles: [
                          CircleMarker(point: targetPoint, radius: (checkpoint?.radiusMeters ?? 30).toDouble(), useRadiusInMeter: true, color: tokens.statusVerified.withValues(alpha: 0.14), borderColor: tokens.statusVerified, borderStrokeWidth: 2),
                          CircleMarker(point: officerPoint, radius: checkin.accuracyMeters.clamp(5, 100), useRadiusInMeter: true, color: tokens.accentFill.withValues(alpha: 0.16), borderColor: tokens.accentOperational, borderStrokeWidth: 1.5),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(point: targetPoint, width: 34, height: 34, child: Icon(Icons.flag_circle_rounded, color: tokens.statusVerified, size: 30)),
                          Marker(point: officerPoint, width: 22, height: 22, child: DecoratedBox(decoration: BoxDecoration(color: tokens.accentFill, shape: BoxShape.circle, border: Border.all(color: tokens.inkPrimary, width: 2)))),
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

  Widget _buildMetaColumn(BuildContext context, WidgetRef ref, CivicTokens tokens) {
    final textTheme = Theme.of(context).textTheme;
    final logsAsync = ref.watch(checkinAuditLogsProvider(checkin.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ForensicStrip(
          title: 'Metadata Forensik (Dual-GPS · EXIF · SHA-256)',
          layout: ForensicStripLayout.table,
          entries: buildForensicEntriesForCheckin(checkin),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kendala / Flag Otomatis', style: textTheme.titleMedium),
                const SizedBox(height: CivicTokens.spaceXs),
                if (checkin.flagReasons.isEmpty)
                  const StatusBadge.custom(label: 'Tanpa Kendala', icon: Icons.check_circle_outline, tone: StatusTone.verified, compact: true)
                else
                  for (final r in checkin.flagReasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '- ${r.labelId}',
                        style: textTheme.bodyMedium?.copyWith(color: r.isHardFail ? tokens.statusEmergencyText : tokens.statusFlagged),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Riwayat Log Audit', style: textTheme.titleMedium),
                const SizedBox(height: CivicTokens.spaceSm),
                logsAsync.when(
                  loading: () => const LoadingStateView(message: 'Memuat riwayat audit...'),
                  error: (error, _) => ErrorStateView.fromFailure(AppFailure.fromException(error), onRetry: () => ref.invalidate(checkinAuditLogsProvider(checkin.id))),
                  data: (logs) => logs.isEmpty
                      ? Text('Belum ada catatan audit tambahan.', style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary))
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final log in logs) ...[
                              Text('${log.action.labelId} · ${log.actorName ?? 'Sistem Otomatis'}', style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                              Text(formatForensicWibDateTime(log.createdAt), style: tokens.forensicMono.copyWith(fontSize: 11.5, color: tokens.inkSecondary)),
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
        const SizedBox(height: CivicTokens.spaceMd),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openDecision(context, ManualReviewStatus.manualRejected),
                icon: Icon(Icons.cancel_outlined, color: tokens.statusEmergencyText),
                label: Text('Tolak Pemeriksaan', style: TextStyle(color: tokens.statusEmergencyText)),
              ),
            ),
            const SizedBox(width: CivicTokens.spaceSm),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _openDecision(context, ManualReviewStatus.manualApproved),
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Setujui Pemeriksaan'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final checkpoints = ref.watch(siteCheckpointsProvider((siteId: siteId, activeOnly: false))).asData?.value;
    Checkpoint? matched;
    for (final cp in checkpoints ?? const <Checkpoint>[]) {
      if (cp.id == checkin.checkpointId) {
        matched = cp;
        break;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final visual = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_buildPhotoCard(context, ref, tokens), const SizedBox(height: CivicTokens.spaceMd), _buildMiniMap(context, ref, tokens, matched)],
        );
        final meta = _buildMetaColumn(context, ref, tokens);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: compactTwoColumn && constraints.maxWidth >= 600
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: visual), const SizedBox(width: CivicTokens.spaceLg), Expanded(child: meta)])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [visual, const SizedBox(height: CivicTokens.spaceMd), meta]),
        );
      },
    );
  }
}

/// Mobile route wrapper for [AdminAuditInspectorPane].
class AdminAuditDetailScreen extends ConsumerStatefulWidget {
  const AdminAuditDetailScreen({super.key, required this.siteId, required this.checkin, this.evidenceImageBuilder});

  final String siteId;
  final PatrolCheckin checkin;
  final EvidenceImageBuilder? evidenceImageBuilder;

  @override
  ConsumerState<AdminAuditDetailScreen> createState() => _AdminAuditDetailScreenState();
}

class _AdminAuditDetailScreenState extends ConsumerState<AdminAuditDetailScreen> {
  late PatrolCheckin _checkin;

  @override
  void initState() {
    super.initState();
    _checkin = widget.checkin;
  }

  @override
  Widget build(BuildContext context) {
    final title = [
      if (_checkin.checkpointCode != null && _checkin.checkpointCode!.isNotEmpty) _checkin.checkpointCode!,
      _checkin.targetDisplayLabel,
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, overflow: TextOverflow.ellipsis),
            Text(_checkin.officerName ?? 'Petugas Patroli', style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: CivicTokens.spaceMd),
            child: Center(child: StatusBadge(status: statusBadgeForCheckin(_checkin.effectiveStatus), compact: true)),
          ),
        ],
      ),
      body: SafeArea(
        child: AdminAuditInspectorPane(
          siteId: widget.siteId,
          checkin: _checkin,
          evidenceImageBuilder: widget.evidenceImageBuilder,
          onReviewUpdated: (updated) => setState(() => _checkin = updated),
        ),
      ),
    );
  }
}
