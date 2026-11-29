import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/checkin/offline_queue_sheet.dart';
import 'package:ronda_app/presentation/checkin/qr_scan_screen.dart';
import 'package:ronda_app/presentation/map/checkpoint_detail_sheet.dart';
import 'package:ronda_app/presentation/map/checkpoint_editor_sheet.dart';
import 'package:ronda_app/presentation/map/patrol_map_canvas.dart';
import 'package:ronda_app/presentation/map/patrol_map_widgets.dart';
import 'package:ronda_app/presentation/map/qr_poster_screen.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Role-aware interactive patrol map coordinator with Officer check-in launch and offline sync pill.
class PatrolMapScreen extends ConsumerStatefulWidget {
  const PatrolMapScreen({
    super.key,
    required this.activeMembership,
    this.onStartOfficerCheckin,
    this.qrScannerBuilder,
  });

  final SiteMembershipWithSite activeMembership;
  final ValueChanged<Checkpoint>? onStartOfficerCheckin;
  final QrScannerViewBuilder? qrScannerBuilder;

  @override
  ConsumerState<PatrolMapScreen> createState() => _PatrolMapScreenState();
}

class _PatrolMapScreenState extends ConsumerState<PatrolMapScreen> {
  final MapController _mapController = MapController();
  bool _isAdminPlacing = false;

  Site get _site => widget.activeMembership.site;
  SiteRole get _role => widget.activeMembership.membership.role;
  LatLng get _siteCenter => LatLng(_site.centerLat, _site.centerLng);

  void _showSnack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  void _recenterMap(LocationReading? reading) {
    final target = reading != null
        ? LatLng(reading.latitude, reading.longitude)
        : _siteCenter;
    _mapController.move(target, 16.5);
  }

  Future<void> _openOfflineQueueSheet() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => OfflineQueueSheet(siteId: _site.id),
  );

  Future<void> _launchQrCheckin({
    required List<Checkpoint> checkpoints,
    Checkpoint? expectedCheckpoint,
  }) async {
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute<CheckinSubmitOutcome>(
        builder: (_) => QrScanScreen(
          site: _site,
          checkpoints: checkpoints,
          expectedCheckpoint: expectedCheckpoint,
          scannerBuilder: widget.qrScannerBuilder,
        ),
      ),
    );
    if (!mounted || outcome == null) return;
    _showSnack(
      outcome.isQueuedOffline
          ? 'Check-in tersimpan di antrean offline. Akan disinkronkan otomatis saat online.'
          : 'Check-in berhasil dikirim dan dievaluasi server.',
    );
  }

  Future<void> _openEditorSheet({
    required LatLng point,
    required int nextSortOrder,
    Checkpoint? existing,
  }) async {
    final saved = await showModalBottomSheet<Checkpoint>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CheckpointEditorSheet(
        siteId: _site.id,
        initialLatitude: point.latitude,
        initialLongitude: point.longitude,
        defaultRadiusMeters: _site.defaultGeofenceMeters,
        nextSortOrder: nextSortOrder,
        existing: existing,
      ),
    );
    if (!mounted || saved == null) return;
    setState(() => _isAdminPlacing = false);
    _showSnack(
      existing != null
          ? 'Pos ${saved.code} diperbarui.'
          : 'Pos ${saved.code} berhasil ditambahkan.',
    );
  }

  Future<void> _confirmDeactivate(Checkpoint checkpoint) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Nonaktifkan ${checkpoint.code}?'),
        content: Text(
          'Pos ${checkpoint.name} tidak lagi tampil pada rute patroli aktif petugas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Nonaktifkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(checkpointActionControllerProvider.notifier)
          .deactivateCheckpoint(checkpoint.id);
      _showSnack('Pos ${checkpoint.code} dinonaktifkan.');
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    }
  }

  Future<void> _openCheckpointDetail({
    required Checkpoint checkpoint,
    required List<Checkpoint> allCheckpoints,
    required CheckpointPatrolSummary? summary,
    required LocationReading? userLocation,
  }) async {
    final status = resolveCheckpointVisualStatus(
      checkpoint: checkpoint,
      summary: summary,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => CheckpointDetailSheet(
        checkpoint: checkpoint,
        role: _role,
        visualStatus: status,
        summary: summary,
        userLocation: userLocation,
        onFocusMap: () {
          Navigator.of(sheetContext).pop();
          _mapController.move(
            LatLng(checkpoint.latitude, checkpoint.longitude),
            17,
          );
        },
        onStartCheckin: () {
          Navigator.of(sheetContext).pop();
          final handler = widget.onStartOfficerCheckin;
          if (handler != null) {
            handler(checkpoint);
          } else {
            _launchQrCheckin(
              checkpoints: allCheckpoints,
              expectedCheckpoint: checkpoint,
            );
          }
        },
        onOpenQrPoster: () {
          Navigator.of(sheetContext).pop();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  QrPosterScreen(site: _site, checkpoint: checkpoint),
            ),
          );
        },
        onEditCheckpoint: () {
          Navigator.of(sheetContext).pop();
          _openEditorSheet(
            point: LatLng(checkpoint.latitude, checkpoint.longitude),
            nextSortOrder: allCheckpoints.length,
            existing: checkpoint,
          );
        },
        onDeactivateCheckpoint: () {
          Navigator.of(sheetContext).pop();
          _confirmDeactivate(checkpoint);
        },
      ),
    );
  }

  AsyncValueLikeLocation _resolveLocationPill(
    AsyncValue<LocationReading?> locationAsync,
  ) {
    return locationAsync.when(
      loading: () => const AsyncValueLikeLocation(
        label: 'Mencari sinyal GPS...',
        icon: Icons.gps_not_fixed_outlined,
        tone: StatusTone.offline,
      ),
      error: (_, _) => const AsyncValueLikeLocation(
        label: 'GPS belum aktif (ketuk ulang)',
        icon: Icons.gps_off_outlined,
        tone: StatusTone.flagged,
      ),
      data: (reading) {
        if (reading == null) {
          return const AsyncValueLikeLocation(
            label: 'GPS tidak tersedia',
            icon: Icons.gps_off_outlined,
            tone: StatusTone.offline,
          );
        }
        if (reading.isMocked) {
          return const AsyncValueLikeLocation(
            label: 'Fake GPS terdeteksi',
            icon: Icons.gpp_bad_outlined,
            tone: StatusTone.rejected,
          );
        }
        return AsyncValueLikeLocation(
          label: 'GPS ${reading.accuracyMeters.toStringAsFixed(0)} m',
          icon: Icons.gps_fixed_outlined,
          tone: reading.accuracyMeters <= 35
              ? StatusTone.verified
              : StatusTone.flagged,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final query = (siteId: _site.id, activeOnly: _role != SiteRole.admin);
    final checkpointsAsync = ref.watch(siteCheckpointsProvider(query));
    final summaryById =
        ref.watch(sitePatrolSummaryProvider(_site.id)).asData?.value ??
        const <String, CheckpointPatrolSummary>{};
    final locationAsync = ref.watch(liveLocationProvider);
    final userLocation = locationAsync.asData?.value;
    final pendingOfflineCount =
        ref.watch(pendingOfflineCountProvider(_site.id)).asData?.value ?? 0;
    final activeSosEvents =
        ref.watch(activeSosEventsProvider(_site.id)).asData?.value ?? const [];
    final activeEmptyHouses = _role.isStaff
        ? (ref
                  .watch(emptyHouseWatchesProvider(_site.id))
                  .asData
                  ?.value
                  .where((w) => w.status == EmptyHouseStatus.active)
                  .toList(growable: false) ??
              const <EmptyHouseWatch>[])
        : const <EmptyHouseWatch>[];

    return checkpointsAsync.when(
      loading: () => const LoadingStateView(
        message: 'Memuat peta dan pos patroli wilayah...',
      ),
      error: (error, _) => ErrorStateView.fromFailure(
        AppFailure.fromException(error),
        title: 'Gagal memuat pos patroli',
        onRetry: () => ref.invalidate(siteCheckpointsProvider(query)),
      ),
      data: (checkpoints) {
        final activeCheckpoints =
            checkpoints.where((cp) => cp.isActive).toList(growable: false);
        final verifiedCount = activeCheckpoints
            .where((cp) => (summaryById[cp.id]?.verifiedCount ?? 0) > 0)
            .length;

        final mapCanvas = Stack(
          children: [
            PatrolMapCanvas(
              siteId: _site.id,
              role: _role,
              mapController: _mapController,
              initialCenter: _siteCenter,
              enableTiles: enableTiles,
              checkpoints: checkpoints,
              summaryById: summaryById,
              isAdminPlacing: _isAdminPlacing,
              userLocation: userLocation,
              activeSosEvents: activeSosEvents,
              onTapSos: (sos) => context.go(AppRoutes.sosDetail(sos.id)),
              activeEmptyHouses: activeEmptyHouses,
              onTapEmptyHouse: (watch) => _showEmptyHouseSheet(watch),
              onTapMap: (point) {
                if (_role == SiteRole.admin && _isAdminPlacing) {
                  _openEditorSheet(
                    point: point,
                    nextSortOrder: checkpoints.length,
                  );
                }
              },
              onTapCheckpoint: (cp) => _openCheckpointDetail(
                checkpoint: cp,
                allCheckpoints: checkpoints,
                summary: summaryById[cp.id],
                userLocation: userLocation,
              ),
              onRecenter: () => _recenterMap(userLocation),
              onAdminAddAction: () => _isAdminPlacing
                  ? _openEditorSheet(
                      point: _siteCenter,
                      nextSortOrder: checkpoints.length,
                    )
                  : setState(() => _isAdminPlacing = true),
            ),
            if (_role == SiteRole.officer && activeCheckpoints.isNotEmpty)
              Positioned(
                left: CivicTokens.spaceLg,
                bottom: CivicTokens.spaceLg,
                child: FilledButton.icon(
                  onPressed: () =>
                      _launchQrCheckin(checkpoints: activeCheckpoints),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan Pos Patroli'),
                ),
              ),
          ],
        );

        final listPanel = CheckpointListPanel(
          checkpoints: checkpoints,
          summaryById: summaryById,
          role: _role,
          userLocation: userLocation,
          onSelectCheckpoint: (cp) => _openCheckpointDetail(
            checkpoint: cp,
            allCheckpoints: checkpoints,
            summary: summaryById[cp.id],
            userLocation: userLocation,
          ),
          onAddCheckpoint: _role == SiteRole.admin
              ? () => _openEditorSheet(
                  point: _siteCenter,
                  nextSortOrder: checkpoints.length,
                )
              : null,
        );

        return Column(
          children: [
            MapTopStatusBar(
              activeCount: activeCheckpoints.length,
              verifiedCount: verifiedCount,
              locationAsync: _resolveLocationPill(locationAsync),
              onRetryLocation: () => ref.invalidate(liveLocationProvider),
              isAdminPlacing: _isAdminPlacing,
              onCancelAdminPlacing: () =>
                  setState(() => _isAdminPlacing = false),
            ),
            if (_role == SiteRole.officer && pendingOfflineCount > 0)
              OfficerPendingSyncBar(
                pendingCount: pendingOfflineCount,
                onTap: _openOfflineQueueSheet,
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => constraints.maxWidth >= 840
                    ? Row(
                        children: [
                          Expanded(flex: 3, child: mapCanvas),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: tokens.borderHairline,
                          ),
                          Expanded(flex: 2, child: listPanel),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(flex: 3, child: mapCanvas),
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: tokens.borderHairline,
                          ),
                          Expanded(flex: 2, child: listPanel),
                        ],
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showEmptyHouseSheet(EmptyHouseWatch watch) {
    if (!_role.isStaff) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pantauan Rumah Kosong', style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(watch.houseLabel, style: textTheme.titleMedium),
              const SizedBox(height: CivicTokens.spaceSm),
              Text(
                'Periode: ${formatIndonesianDate(watch.startDate)} - ${formatIndonesianDate(watch.endDate)}',
                style: textTheme.bodyMedium,
              ),
              Text(
                'Kontak Darurat: ${watch.emergencyContact}',
                style: textTheme.bodyMedium,
              ),
              if (watch.notes.trim().isNotEmpty) ...[
                const SizedBox(height: CivicTokens.spaceXs),
                Text('Catatan: ${watch.notes}', style: textTheme.bodyMedium),
              ],
              const SizedBox(height: CivicTokens.spaceLg),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
