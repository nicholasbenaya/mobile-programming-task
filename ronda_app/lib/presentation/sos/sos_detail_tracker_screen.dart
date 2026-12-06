import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/shared/evidence_photo_viewer.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/shared/v3_ambient_hero_card.dart';
import 'package:ronda_app/presentation/sos/sos_realtime_notification_watcher.dart';
import 'package:ronda_app/presentation/sos/sos_resolve_dialog.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// V3 Crimson Ambient Live SOS Tracker with SLA timer, 200 m map ring, broadcast & resolution.
class SosDetailTrackerScreen extends ConsumerStatefulWidget {
  const SosDetailTrackerScreen({
    super.key,
    required this.sosId,
    this.nowProvider,
    this.photoPicker,
  });

  final String sosId;
  final DateTime Function()? nowProvider;
  final SosPhotoPicker? photoPicker;

  @override
  ConsumerState<SosDetailTrackerScreen> createState() => _SosDetailTrackerScreenState();
}

class _SosDetailTrackerScreenState extends ConsumerState<SosDetailTrackerScreen> {
  static const Duration _activePollInterval = Duration(seconds: 5);
  bool _isBusy = false;
  AppLifecycleListener? _lifecycleListener;
  Timer? _activeRefreshTimer;
  String? _pollingSiteId;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _refreshSosStreams);
  }

  @override
  void dispose() {
    _cancelActiveRefreshTimer();
    _lifecycleListener?.dispose();
    super.dispose();
  }

  void _refreshSosStreams() {
    if (!mounted) return;
    final siteId = ref.read(activeMembershipProvider)?.site.id;
    if (siteId == null) return;
    ref.invalidate(activeSosEventsProvider(siteId));
    ref.invalidate(sosHistoryProvider(siteId));
  }

  void _cancelActiveRefreshTimer() {
    _activeRefreshTimer?.cancel();
    _activeRefreshTimer = null;
    _pollingSiteId = null;
  }

  void _syncActiveRefreshTimer({required String? siteId, required bool shouldPoll}) {
    if (!shouldPoll || siteId == null) {
      _cancelActiveRefreshTimer();
      return;
    }
    if ((_activeRefreshTimer?.isActive ?? false) && _pollingSiteId == siteId) return;
    _cancelActiveRefreshTimer();
    _pollingSiteId = siteId;
    _activeRefreshTimer = Timer.periodic(_activePollInterval, (_) => _refreshSosStreams());
  }

  Future<void> _runAction(Future<void> Function() action, String okMsg) async {
    setState(() => _isBusy = true);
    try {
      await action();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okMsg)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppFailure.fromException(error).message)));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<String?> _promptNote({required String title, required String label, required String confirmLabel}) =>
      showDialog<String>(context: context, builder: (_) => SosNotePromptDialog(title: title, label: label, confirmLabel: confirmLabel));

  Future<void> _resolveSosWithNote(Site site, SosEvent sos) async {
    final result = await showDialog<SosResolveResult>(context: context, builder: (_) => SosResolveDialog(photoPicker: widget.photoPicker));
    if (result == null) return;
    await _runAction(
      () => ref.read(sosActionControllerProvider.notifier).resolveSos(
        siteId: site.id,
        sosId: sos.id,
        resolutionNote: result.resolutionNote,
        localPhotoPath: result.localPhotoPath,
        resolutionPhotoBytes: result.resolutionPhotoBytes,
      ),
      'Insiden darurat ditandai selesai.',
    );
  }

  void _navigateBack(BuildContext context, String homeRoute) {
    if (GoRouter.maybeOf(context) != null) {
      context.canPop() ? context.pop() : context.go(homeRoute);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  String _formatSlaTimer(SosEvent sos, Site site) {
    final elapsed = (widget.nowProvider?.call() ?? DateTime.now()).toUtc().difference(sos.triggeredAt.toUtc());
    final mins = elapsed.inMinutes.clamp(0, 999);
    final secs = (elapsed.inSeconds % 60).clamp(0, 59).toString().padLeft(2, '0');
    final sla = site.sosEscalationMinutes;
    if (!sos.isActive) return 'Ditutup (${sos.status.labelId})';
    return (sos.isEscalated || mins >= sla) ? 'SLA $sla mnt terlewati · $mins:$secs' : 'Target Respons $sla mnt · Berjalan $mins:$secs';
  }

  Widget _buildEmptyTracker(BuildContext context, String homeRoute, String desc) => EmptyStateView(
    title: 'Pelacak SOS #${widget.sosId}',
    description: desc,
    icon: Icons.emergency_outlined,
    actionLabel: 'Kembali ke Beranda',
    onAction: () => context.go(homeRoute),
  );

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeMembershipProvider);
    final homeRoute = active != null ? AppRoutes.homeForRole(active.membership.role) : AppRoutes.onboarding;
    if (active == null) {
      _syncActiveRefreshTimer(siteId: null, shouldPoll: false);
      return Scaffold(
        appBar: AppBar(title: const Text('Pelacak Darurat SOS')),
        body: SafeArea(child: _buildEmptyTracker(context, homeRoute, 'Pilih wilayah aktif terlebih dahulu untuk melihat status panggilan darurat.')),
      );
    }

    final site = active.site;
    final sosAsync = ref.watch(sosEventByIdProvider((siteId: site.id, sosId: widget.sosId)));
    final currentSos = sosAsync.asData?.value;
    _syncActiveRefreshTimer(siteId: site.id, shouldPoll: currentSos != null && currentSos.isActive);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Kembali ke Beranda', onPressed: () => _navigateBack(context, homeRoute), icon: const Icon(Icons.arrow_back)),
        title: const Text('Pelacak Darurat SOS'),
        actions: [
          if (currentSos != null)
            Padding(
              padding: const EdgeInsets.only(right: CivicTokens.spaceMd),
              child: Center(child: StatusBadge.custom(label: currentSos.status.labelId, icon: currentSos.status.icon, tone: currentSos.status.tone, compact: true)),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SosRealtimeNotificationWatcher(activeMembership: active),
            Expanded(
              child: sosAsync.when(
                loading: () => const LoadingStateView(message: 'Memuat status respons darurat secara langsung...'),
                error: (error, _) => ErrorStateView.fromFailure(AppFailure.fromException(error), title: 'Gagal memuat data panggilan darurat', onRetry: _refreshSosStreams),
                data: (sos) => sos == null
                    ? _buildEmptyTracker(context, homeRoute, 'Kejadian SOS ini tidak ditemukan pada daftar aktif atau riwayat wilayah saat ini.')
                    : _buildContent(context, sos, site, active.membership.role, active.membership.userId),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, SosEvent sos, Site site, SiteRole role, String userId) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final userLoc = ref.watch(liveLocationProvider).asData?.value;
    final point = LatLng(sos.latitude, sos.longitude);
    final responderPoint = userLoc != null ? LatLng(userLoc.latitude, userLoc.longitude) : null;
    final dist = responderPoint == null
        ? null
        : HaversineCalculator.distanceMeters(lat1: responderPoint.latitude, lng1: responderPoint.longitude, lat2: sos.latitude, lng2: sos.longitude);
    final canCancel = sos.isActive && (sos.reporterId == userId || role == SiteRole.admin);
    final notifier = ref.read(sosActionControllerProvider.notifier);

    return ListView(
      padding: EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceLg, CivicTokens.spaceLg, MediaQuery.viewPaddingOf(context).bottom + CivicTokens.space2xl),
      children: [
        V3AmbientHeroCard(
          mood: sos.isActive ? V3HeroMood.activeSosCrimson : V3HeroMood.daytimeSky,
          eyebrowLabel: sos.isBroadcastToResidents ? 'DARURAT MASSAL · SIARAN WARGA 200 M' : 'DARURAT PETUGAS JAGA',
          eyebrowIcon: Icons.emergency_share_rounded,
          trailingBadgeLabel: _formatSlaTimer(sos, site),
          title: sos.category.labelId,
          subtitle: 'Pelapor: ${sos.reporterName ?? 'Warga Wilayah'}${sos.addressNote.isNotEmpty ? ' · ${sos.addressNote}' : ''}${sos.note.trim().isNotEmpty ? '\nCatatan: ${sos.note}' : ''}',
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        ClipRRect(
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: SizedBox(
            height: 204,
            child: ColoredBox(
              color: tokens.surfaceSubtle,
              child: FlutterMap(
                options: MapOptions(initialCenter: point, initialZoom: 16.2, interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom)),
                children: [
                  if (enableTiles) TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'id.rondadigital.ronda_app'),
                  CircleLayer(circles: [CircleMarker(point: point, radius: sos.broadcastRadiusMeters.toDouble(), useRadiusInMeter: true, color: tokens.statusEmergency.withValues(alpha: sos.isBroadcastToResidents ? 0.16 : 0.08), borderColor: tokens.statusEmergency, borderStrokeWidth: 2)]),
                  MarkerLayer(markers: [
                    Marker(point: point, width: 44, height: 44, child: Icon(Icons.emergency_rounded, color: tokens.statusEmergency, size: 38)),
                    if (responderPoint != null) Marker(point: responderPoint, width: 22, height: 22, child: DecoratedBox(decoration: BoxDecoration(color: tokens.brandPrimary, shape: BoxShape.circle, border: Border.all(color: tokens.onBrandPrimary, width: 2)))),
                  ]),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceSm),
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceMd),
            child: Row(children: [
              Icon(Icons.directions_run_rounded, color: tokens.brandPrimary, size: 20),
              const SizedBox(width: CivicTokens.spaceSm),
              Expanded(child: Text(dist != null ? 'Jarak Anda ke lokasi darurat: ${dist.toStringAsFixed(0)} m (Ring ${sos.broadcastRadiusMeters} m)' : 'Ring siaran warga ${sos.broadcastRadiusMeters} m · Petugas aktif: ${sos.responderName ?? 'Menunggu tanggapan'}', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary))),
            ]),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        ForensicStrip(
          title: 'Kronologi & Koordinat Darurat',
          layout: ForensicStripLayout.table,
          entries: [
            ForensicEntry(label: 'Koordinat Kejadian', value: ForensicStrip.formatCoordinates(sos.latitude, sos.longitude)),
            ForensicEntry(label: 'Waktu Dipicu', value: formatForensicWibDateTime(sos.triggeredAt)),
            if (sos.broadcastToResidentsAt != null) ForensicEntry(label: 'Siaran Warga (${sos.broadcastRadiusMeters} m)', value: formatForensicWibDateTime(sos.broadcastToResidentsAt!)),
            if (sos.acknowledgedAt != null) ForensicEntry(label: 'Ditanggapi (${sos.responderName ?? 'Petugas'})', value: formatForensicWibDateTime(sos.acknowledgedAt!)),
            if (sos.onSceneAt != null) ForensicEntry(label: 'Tiba di Lokasi', value: formatForensicWibDateTime(sos.onSceneAt!)),
            if (sos.resolvedAt != null) ForensicEntry(label: 'Diselesaikan', value: formatForensicWibDateTime(sos.resolvedAt!)),
            if (sos.resolutionNote != null && sos.resolutionNote!.isNotEmpty) ForensicEntry(label: 'Catatan Penanganan', value: sos.resolutionNote!),
            if (sos.cancelReason != null && sos.cancelReason!.isNotEmpty) ForensicEntry(label: 'Alasan Pembatalan', value: sos.cancelReason!),
          ],
        ),
        if ((sos.resolutionPhotoPath?.trim().isNotEmpty ?? false)) ...[
          const SizedBox(height: CivicTokens.spaceMd),
          Material(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Foto Bukti Penyelesaian SOS', style: textTheme.titleSmall),
                const SizedBox(height: CivicTokens.spaceSm),
                EvidencePhotoPreview(
                  signedUrlAsync: ref.watch(sosEvidenceSignedUrlProvider(sos.resolutionPhotoPath!.trim())),
                  title: 'Foto Bukti Penyelesaian SOS',
                  caption: sos.resolutionNote,
                  onRetry: () => ref.invalidate(sosEvidenceSignedUrlProvider(sos.resolutionPhotoPath!.trim())),
                ),
              ]),
            ),
          ),
        ],
        if (sos.isActive) ...[
          const SizedBox(height: CivicTokens.spaceLg),
          if (role.isStaff) ...[
            if (sos.status == SosStatus.open)
              FilledButton.icon(onPressed: _isBusy ? null : () => _runAction(() => notifier.acknowledgeSos(siteId: site.id, sosId: sos.id), 'Status diperbarui: Menuju Lokasi.'), icon: const Icon(Icons.directions_run_rounded), label: const Text('Tanggapi & Menuju Lokasi')),
            if (sos.status == SosStatus.acknowledged)
              FilledButton.icon(onPressed: _isBusy ? null : () => _runAction(() => notifier.markOnScene(siteId: site.id, sosId: sos.id), 'Status diperbarui: Petugas sudah di lokasi.'), icon: const Icon(Icons.location_on_outlined), label: const Text('Tandai Saya Sudah di Lokasi')),
            if (sos.status == SosStatus.onScene)
              FilledButton.icon(onPressed: _isBusy ? null : () => _resolveSosWithNote(site, sos), icon: const Icon(Icons.check_circle_outline), label: const Text('Selesaikan SOS')),
            const SizedBox(height: CivicTokens.spaceSm),
            if (!sos.isBroadcastToResidents)
              OutlinedButton.icon(onPressed: _isBusy ? null : () => _runAction(() => notifier.broadcastSosToResidents(siteId: site.id, sosId: sos.id), 'Peringatan darurat disiarkan ke warga dalam radius 200 m.'), icon: Icon(Icons.campaign_outlined, color: tokens.statusEmergencyText), label: Text('Siarkan ke Warga 200 m', style: TextStyle(color: tokens.statusEmergencyText)))
            else
              const Align(alignment: Alignment.centerLeft, child: StatusBadge.custom(label: 'Siaran Warga 200 m Aktif', icon: Icons.campaign_outlined, tone: StatusTone.rejected, compact: true)),
            if (sos.status == SosStatus.open || sos.status == SosStatus.acknowledged) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(onPressed: _isBusy ? null : () => _resolveSosWithNote(site, sos), icon: const Icon(Icons.check_circle_outline), label: const Text('Selesaikan SOS')),
            ],
          ],
          if (canCancel) ...[
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : () async {
                final reason = await _promptNote(title: 'Batalkan Panggilan Darurat', label: 'Alasan pembatalan panggilan', confirmLabel: 'Konfirmasi Batal');
                if (reason != null) await _runAction(() => notifier.cancelFalseAlarm(siteId: site.id, sosId: sos.id, cancelReason: reason), 'Panggilan darurat berhasil dibatalkan.');
              },
              icon: Icon(Icons.cancel_outlined, color: tokens.statusEmergencyText),
              label: Text('Batalkan Panggilan Darurat', style: TextStyle(color: tokens.statusEmergencyText)),
            ),
          ],
        ],
      ],
    );
  }
}
