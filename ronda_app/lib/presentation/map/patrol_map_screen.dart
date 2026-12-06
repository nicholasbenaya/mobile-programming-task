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
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/presentation/checkin/forensic_camera_screen.dart';
import 'package:ronda_app/presentation/checkin/offline_queue_sheet.dart';
import 'package:ronda_app/presentation/checkin/qr_scan_screen.dart';
import 'package:ronda_app/presentation/home/officer_shift_status_card.dart';
import 'package:ronda_app/presentation/map/checkpoint_detail_sheet.dart';
import 'package:ronda_app/presentation/map/checkpoint_editor_sheet.dart';
import 'package:ronda_app/presentation/map/patrol_map_canvas.dart';
import 'package:ronda_app/presentation/map/patrol_map_widgets.dart';
import 'package:ronda_app/presentation/map/qr_poster_screen.dart';
import 'package:ronda_app/presentation/shared/permission_disclosure_dialog.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

const LatLng _kDefaultPublicMapCenter = LatLng(-7.25747, 112.75209);

/// Progressive V3 `Peta` tab supporting Unregistered (<= 1 km), Resident (aggregate), Officer, and Admin Hybrid CRUD.
class PatrolMapScreen extends ConsumerStatefulWidget {
  const PatrolMapScreen({super.key, this.activeMembership, this.onStartOfficerCheckin, this.qrScannerBuilder});

  final SiteMembershipWithSite? activeMembership;
  final ValueChanged<Checkpoint>? onStartOfficerCheckin;
  final QrScannerViewBuilder? qrScannerBuilder;

  @override
  ConsumerState<PatrolMapScreen> createState() => _PatrolMapScreenState();
}

class _PatrolMapScreenState extends ConsumerState<PatrolMapScreen> {
  final MapController _mapController = MapController();
  bool _isAdminPlacing = false;

  void _showSnack(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _recenterMap(LocationReading? reading, LatLng fallback) => _mapController.move(
    reading != null ? LatLng(reading.latitude, reading.longitude) : fallback,
    16.5,
  );

  AsyncValueLikeLocation _resolveLocationPill(AsyncValue<LocationReading?> locAsync) => locAsync.when(
    loading: () => const AsyncValueLikeLocation(label: 'Mencari sinyal GPS...', icon: Icons.gps_not_fixed_outlined, tone: StatusTone.offline),
    error: (_, _) => const AsyncValueLikeLocation(label: 'GPS belum aktif (ketuk ulang)', icon: Icons.gps_off_outlined, tone: StatusTone.flagged),
    data: (r) => r == null
        ? const AsyncValueLikeLocation(label: 'GPS tidak tersedia', icon: Icons.gps_off_outlined, tone: StatusTone.offline)
        : r.isMocked
        ? const AsyncValueLikeLocation(label: 'Lokasi palsu terdeteksi', icon: Icons.gpp_bad_outlined, tone: StatusTone.rejected)
        : AsyncValueLikeLocation(
            label: 'GPS ${r.accuracyMeters.toStringAsFixed(0)} m',
            icon: Icons.gps_fixed_outlined,
            tone: r.accuracyMeters <= 35 ? StatusTone.verified : StatusTone.flagged,
          ),
  );

  Future<void> _retryLocationWithDisclosure() async {
    if (!await ensurePermissionDisclosureAccepted(context, ref, kind: PermissionDisclosureKind.location) || !mounted) return;
    ref.invalidate(liveLocationProvider);
  }

  PatrolSchedule? _requireActiveOfficerShift(Site site) {
    if (widget.activeMembership?.membership.role != SiteRole.officer) return null;
    final gate = ref.read(officerShiftGateProvider(site.id));
    if (gate.activeShift == null) {
      _showSnack(officerShiftBlockedMessage(gate));
      return null;
    }
    return gate.activeShift;
  }

  Future<void> _launchQrCheckin({required Site site, required List<Checkpoint> checkpoints, Checkpoint? expected}) async {
    final isOfficer = widget.activeMembership?.membership.role == SiteRole.officer;
    if (isOfficer && _requireActiveOfficerShift(site) == null) return;
    if (!await ensurePermissionDisclosureAccepted(context, ref, kind: PermissionDisclosureKind.cameraAndLocation) || !mounted) return;
    final activeShift = isOfficer ? _requireActiveOfficerShift(site) : null;
    if (isOfficer && activeShift == null) return;
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute<CheckinSubmitOutcome>(
        builder: (_) => QrScanScreen(site: site, checkpoints: checkpoints, expectedCheckpoint: expected, activeSchedule: activeShift, scannerBuilder: widget.qrScannerBuilder),
      ),
    );
    if (!mounted || outcome == null) return;
    _showSnack(outcome.isQueuedOffline ? 'Pemeriksaan tersimpan di antrean tanpa sinyal. Akan dikirim otomatis saat terhubung.' : 'Pemeriksaan pos berhasil dikirim dan tercatat.');
  }

  Future<void> _launchEmptyHouseCheckin(Site site, EmptyHouseWatch watch) async {
    final isOfficer = widget.activeMembership?.membership.role == SiteRole.officer;
    if (isOfficer && _requireActiveOfficerShift(site) == null) return;
    if (!await ensurePermissionDisclosureAccepted(context, ref, kind: PermissionDisclosureKind.cameraAndLocation) || !mounted) return;
    final activeShift = isOfficer ? _requireActiveOfficerShift(site) : null;
    if (isOfficer && activeShift == null) return;
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute<CheckinSubmitOutcome>(builder: (_) => ForensicCameraScreen(site: site, emptyHouseWatch: watch, activeSchedule: activeShift)),
    );
    if (!mounted || outcome == null) return;
    _showSnack(outcome.isQueuedOffline ? 'Foto pemeriksaan rumah tersimpan di antrean tanpa sinyal.' : 'Pemeriksaan rumah kosong berhasil tercatat.');
  }

  Future<void> _openEditorSheet({required Site site, required LatLng point, required int nextSortOrder, Checkpoint? existing}) async {
    final saved = await showModalBottomSheet<Checkpoint>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CheckpointEditorSheet(siteId: site.id, initialLatitude: point.latitude, initialLongitude: point.longitude, defaultRadiusMeters: site.defaultGeofenceMeters, nextSortOrder: nextSortOrder, existing: existing),
    );
    if (!mounted || saved == null) return;
    setState(() => _isAdminPlacing = false);
    _showSnack(existing != null ? 'Pos ${saved.code} diperbarui.' : 'Pos ${saved.code} berhasil ditambahkan.');
  }

  Future<void> _confirmDeactivate(Checkpoint checkpoint) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Nonaktifkan ${checkpoint.code}?'),
        content: Text('Pos ${checkpoint.name} tidak lagi tampil pada rute patroli aktif petugas.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Nonaktifkan')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(checkpointActionControllerProvider.notifier).deactivateCheckpoint(checkpoint.id);
      _showSnack('Pos ${checkpoint.code} dinonaktifkan.');
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    }
  }

  Future<void> _openCheckpointDetail({
    required Site site, required SiteRole role, required Checkpoint checkpoint, required List<Checkpoint> allCheckpoints,
    required CheckpointPatrolSummary? summary, required bool verifiedInRound, required bool verifiedByCurrentUser,
    required bool canOfficerCheckIn, required String? shiftLockNotice, required LocationReading? userLocation,
  }) async {
    final status = resolveCheckpointVisualStatus(checkpoint: checkpoint, summary: summary, isVerifiedInCurrentRound: verifiedInRound);
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      builder: (sheetCtx) => CheckpointDetailSheet(
        checkpoint: checkpoint, role: role, visualStatus: status, summary: summary, userLocation: userLocation,
        verifiedInCurrentRound: verifiedInRound, verifiedByCurrentUser: verifiedByCurrentUser, shiftLockNotice: shiftLockNotice,
        onFocusMap: () { Navigator.of(sheetCtx).pop(); _mapController.move(LatLng(checkpoint.latitude, checkpoint.longitude), 17); },
        onStartCheckin: canOfficerCheckIn
            ? () {
                Navigator.of(sheetCtx).pop();
                final handler = widget.onStartOfficerCheckin;
                if (handler != null) { handler(checkpoint); } else { _launchQrCheckin(site: site, checkpoints: allCheckpoints, expected: checkpoint); }
              }
            : null,
        onOpenQrPoster: () { Navigator.of(sheetCtx).pop(); Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => QrPosterScreen(site: site, checkpoint: checkpoint))); },
        onEditCheckpoint: () { Navigator.of(sheetCtx).pop(); _openEditorSheet(site: site, point: LatLng(checkpoint.latitude, checkpoint.longitude), nextSortOrder: allCheckpoints.length, existing: checkpoint); },
        onDeactivateCheckpoint: () { Navigator.of(sheetCtx).pop(); _confirmDeactivate(checkpoint); },
      ),
    );
  }

  void _showEmptyHouseSheet(Site site, SiteRole role, EmptyHouseWatch watch, {required bool canOfficerCheckIn, required String? shiftLockNotice}) {
    if (!role.isStaff) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => EmptyHousePrioritySheet(
        watch: watch, role: role, shiftLockNotice: shiftLockNotice,
        onStartPhotoCheckin: canOfficerCheckIn ? () { Navigator.of(sheetCtx).pop(); _launchEmptyHouseCheckin(site, watch); } : null,
      ),
    );
  }

  Widget _buildUnregisteredMap(bool enableTiles, AsyncValue<LocationReading?> locAsync, LocationReading? userLocation) {
    final center = userLocation != null ? LatLng(userLocation.latitude, userLocation.longitude) : _kDefaultPublicMapCenter;
    final nearbySites = ref
        .watch(nearbyActiveSitesProvider((latitude: center.latitude, longitude: center.longitude, radiusMeters: 1000)))
        .asData?.value ?? const <NearbySiteSummary>[];
    return Column(
      children: [
        MapTopStatusBar(
          activeCount: nearbySites.length,
          verifiedCount: nearbySites.length,
          summaryLabelOverride: '${nearbySites.length} Wilayah Aktif (<= 1 km)',
          locationAsync: _resolveLocationPill(locAsync),
          onRetryLocation: _retryLocationWithDisclosure,
        ),
        Expanded(
          child: PatrolMapCanvas(siteId: 'public', role: SiteRole.resident, mapController: _mapController, initialCenter: center, enableTiles: enableTiles, checkpoints: const <Checkpoint>[], summaryById: const <String, CheckpointPatrolSummary>{}, isAdminPlacing: false, userLocation: userLocation, publicNearbySites: nearbySites, onTapMap: (_) {}, onTapCheckpoint: (_) {}, onRecenter: () => _recenterMap(userLocation, center), onAdminAddAction: () {}),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.activeMembership;
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final locationAsync = ref.watch(liveLocationProvider);
    final userLocation = locationAsync.asData?.value;
    if (active == null) return _buildUnregisteredMap(enableTiles, locationAsync, userLocation);

    final site = active.site;
    final role = active.membership.role;
    final siteCenter = LatLng(site.centerLat, site.centerLng);
    final query = (siteId: site.id, activeOnly: role != SiteRole.admin);
    final checkpointsAsync = ref.watch(siteCheckpointsProvider(query));
    final summaryById = ref.watch(sitePatrolSummaryProvider(site.id)).asData?.value ?? const <String, CheckpointPatrolSummary>{};
    final pendingOfflineCount = ref.watch(pendingOfflineCountProvider(site.id)).asData?.value ?? 0;
    final activeSosEvents = ref.watch(activeSosEventsProvider(site.id)).asData?.value ?? const [];
    final allWatches = ref.watch(emptyHouseWatchesProvider(site.id)).asData?.value ?? const <EmptyHouseWatch>[];
    final activeEmptyHouses = role.isStaff ? allWatches.where((w) => w.status == EmptyHouseStatus.active).toList(growable: false) : const <EmptyHouseWatch>[];
    final ownEmptyHouse = role == SiteRole.resident
        ? allWatches.cast<EmptyHouseWatch?>().firstWhere((w) => w != null && w.residentId == active.membership.userId && w.status == EmptyHouseStatus.active, orElse: () => null)
        : null;
    final shiftCheckins = role.isStaff ? (ref.watch(mapShiftCheckinsProvider(site.id)).asData?.value ?? const <PatrolCheckin>[]) : const <PatrolCheckin>[];
    final shiftGate = role == SiteRole.officer ? ref.watch(officerShiftGateProvider(site.id)) : const OfficerShiftGateState();
    final canOfficerCheckIn = role == SiteRole.officer && shiftGate.canCheckIn;
    final shiftLockNotice = role == SiteRole.officer && !canOfficerCheckIn ? officerShiftBlockedMessage(shiftGate) : null;
    final currentUserId = active.membership.userId;

    return checkpointsAsync.when(
      loading: () => const LoadingStateView(message: 'Memuat peta dan pos patroli wilayah...'),
      error: (error, _) => ErrorStateView.fromFailure(AppFailure.fromException(error), title: 'Gagal memuat pos patroli', onRetry: () => ref.invalidate(siteCheckpointsProvider(query))),
      data: (checkpoints) {
        final activeCheckpoints = checkpoints.where((cp) => cp.isActive).toList(growable: false);
        final nowUtc = ref.watch(scheduleClockProvider)().toUtc();
        final currentWindow = PatrolRoundEngine.resolveWindowForTimestamp(timestamp: nowUtc, config: PatrolRoundConfig.fromSite(site));
        final currentRound = PatrolRoundEngine.evaluateWindow(window: currentWindow, checkpoints: activeCheckpoints, emptyHouseWatches: activeEmptyHouses, checkins: shiftCheckins, nowUtc: nowUtc);
        final roundVerifiedByMeIds = <String>{for (final cp in activeCheckpoints) if (currentRound.isCheckpointVerifiedBy(cp.id, currentUserId)) cp.id};
        final verifiedCount = activeCheckpoints.where((cp) => currentRound.verifiedCheckpointIds.contains(cp.id) || (summaryById[cp.id]?.verifiedCount ?? 0) > 0).length;
        final visibleCheckpoints = role == SiteRole.resident ? const <Checkpoint>[] : checkpoints;

        final mapCanvas = Stack(
          children: [
            PatrolMapCanvas(
              siteId: site.id, role: role, mapController: _mapController, initialCenter: siteCenter, enableTiles: enableTiles,
              checkpoints: visibleCheckpoints, summaryById: summaryById, roundVerifiedCheckpointIds: currentRound.verifiedCheckpointIds,
              isAdminPlacing: _isAdminPlacing, userLocation: userLocation, activeSosEvents: activeSosEvents,
              onTapSos: (sos) => context.go(AppRoutes.sosDetail(sos.id)), activeEmptyHouses: activeEmptyHouses,
              onTapEmptyHouse: (watch) => _showEmptyHouseSheet(site, role, watch, canOfficerCheckIn: canOfficerCheckIn, shiftLockNotice: shiftLockNotice),
              ownEmptyHouse: ownEmptyHouse,
              onTapMap: (pt) { if (role == SiteRole.admin && _isAdminPlacing) _openEditorSheet(site: site, point: pt, nextSortOrder: checkpoints.length); },
              onTapCheckpoint: (cp) => _openCheckpointDetail(site: site, role: role, checkpoint: cp, allCheckpoints: checkpoints, summary: summaryById[cp.id], verifiedInRound: currentRound.verifiedCheckpointIds.contains(cp.id), verifiedByCurrentUser: currentRound.isCheckpointVerifiedBy(cp.id, currentUserId), canOfficerCheckIn: canOfficerCheckIn, shiftLockNotice: shiftLockNotice, userLocation: userLocation),
              onRecenter: () => _recenterMap(userLocation, siteCenter),
              onAdminAddAction: () => _isAdminPlacing
                  ? _openEditorSheet(site: site, point: userLocation != null ? LatLng(userLocation.latitude, userLocation.longitude) : siteCenter, nextSortOrder: checkpoints.length)
                  : setState(() => _isAdminPlacing = true),
            ),
            if (canOfficerCheckIn && activeCheckpoints.isNotEmpty)
              Positioned(
                left: CivicTokens.spaceLg,
                bottom: CivicTokens.spaceLg,
                child: FilledButton.icon(
                  onPressed: () => _launchQrCheckin(site: site, checkpoints: activeCheckpoints),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Pindai QR & Ambil Foto'),
                ),
              ),
          ],
        );

        final bottomPanel = role == SiteRole.resident
            ? ResidentRoundSummaryCard(roundLabel: currentWindow.displayRangeLabel, verifiedCount: verifiedCount, totalActiveCount: activeCheckpoints.length, ownEmptyHouse: ownEmptyHouse)
            : CheckpointListPanel(
                checkpoints: checkpoints, summaryById: summaryById, role: role, userLocation: userLocation,
                roundVerifiedCheckpointIds: currentRound.verifiedCheckpointIds, roundVerifiedByCurrentUserIds: roundVerifiedByMeIds,
                activeEmptyHouses: activeEmptyHouses,
                onSelectEmptyHouse: (w) => _showEmptyHouseSheet(site, role, w, canOfficerCheckIn: canOfficerCheckIn, shiftLockNotice: shiftLockNotice),
                onSelectCheckpoint: (cp) => _openCheckpointDetail(site: site, role: role, checkpoint: cp, allCheckpoints: checkpoints, summary: summaryById[cp.id], verifiedInRound: currentRound.verifiedCheckpointIds.contains(cp.id), verifiedByCurrentUser: currentRound.isCheckpointVerifiedBy(cp.id, currentUserId), canOfficerCheckIn: canOfficerCheckIn, shiftLockNotice: shiftLockNotice, userLocation: userLocation),
                onAddCheckpoint: role == SiteRole.admin ? () => _openEditorSheet(site: site, point: siteCenter, nextSortOrder: checkpoints.length) : null,
              );

        return Column(
          children: [
            MapTopStatusBar(
              activeCount: activeCheckpoints.length,
              verifiedCount: verifiedCount,
              locationAsync: _resolveLocationPill(locationAsync),
              onRetryLocation: _retryLocationWithDisclosure,
              isAdminPlacing: _isAdminPlacing,
              onCancelAdminPlacing: () => setState(() => _isAdminPlacing = false),
              onUseMyLocation: _isAdminPlacing
                  ? () => _openEditorSheet(site: site, point: userLocation != null ? LatLng(userLocation.latitude, userLocation.longitude) : siteCenter, nextSortOrder: checkpoints.length)
                  : null,
            ),
            if (role == SiteRole.officer && pendingOfflineCount > 0)
              OfficerPendingSyncBar(
                pendingCount: pendingOfflineCount,
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => OfflineQueueSheet(siteId: site.id),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => constraints.maxWidth >= 840
                    ? Row(children: [Expanded(flex: 3, child: mapCanvas), Expanded(flex: 2, child: bottomPanel)])
                    : Column(children: [Expanded(flex: 3, child: mapCanvas), if (role == SiteRole.resident) bottomPanel else Expanded(flex: 2, child: bottomPanel)]),
              ),
            ),
          ],
        );
      },
    );
  }
}
