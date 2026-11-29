import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Live SOS Response Tracker reached via FCM deep links (`/sos/:sosId`), banners, or map pins.
class SosDetailTrackerScreen extends ConsumerStatefulWidget {
  const SosDetailTrackerScreen({super.key, required this.sosId});

  final String sosId;

  @override
  ConsumerState<SosDetailTrackerScreen> createState() =>
      _SosDetailTrackerScreenState();
}

class _SosDetailTrackerScreenState
    extends ConsumerState<SosDetailTrackerScreen> {
  bool _isBusy = false;

  Future<void> _runAction(Future<void> Function() action, String okMsg) async {
    setState(() => _isBusy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okMsg)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<String?> _promptNote({
    required String title,
    required String label,
    required String confirmLabel,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _SosNotePromptDialog(
        title: title,
        label: label,
        confirmLabel: confirmLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeMembershipProvider);
    final homeRoute = active != null
        ? AppRoutes.homeForRole(active.membership.role)
        : AppRoutes.onboarding;

    if (active == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pelacak Darurat SOS')),
        body: SafeArea(
          child: EmptyStateView(
            title: 'Pelacak SOS #${widget.sosId}',
            description: 'Pilih wilayah aktif terlebih dahulu untuk melihat status SOS.',
            icon: Icons.emergency_outlined,
            actionLabel: 'Kembali ke Beranda',
            onAction: () => context.go(homeRoute),
          ),
        ),
      );
    }

    final siteId = active.site.id;
    final role = active.membership.role;
    final userId = active.membership.userId;
    final lookup = (siteId: siteId, sosId: widget.sosId);
    final sosAsync = ref.watch(sosEventByIdProvider(lookup));

    final currentSos = sosAsync.asData?.value;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali ke Beranda',
          onPressed: () => context.go(homeRoute),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Pelacak Darurat SOS'),
        actions: [
          if (currentSos != null)
            Padding(
              padding: const EdgeInsets.only(right: CivicTokens.spaceMd),
              child: Center(
                child: StatusBadge.custom(
                  label: currentSos.status.labelId,
                  icon: currentSos.status.icon,
                  tone: currentSos.status.tone,
                  compact: true,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: sosAsync.when(
          loading: () => const LoadingStateView(
            message: 'Memuat status respons SOS secara langsung...',
          ),
          error: (error, _) => ErrorStateView.fromFailure(
            AppFailure.fromException(error),
            title: 'Gagal memuat data SOS',
            onRetry: () {
              ref.invalidate(activeSosEventsProvider(siteId));
              ref.invalidate(sosHistoryProvider(siteId));
            },
          ),
          data: (sos) {
            if (sos == null) {
              return EmptyStateView(
                title: 'Pelacak SOS #${widget.sosId}',
                description:
                    'Kejadian SOS ini tidak ditemukan pada daftar aktif atau riwayat wilayah saat ini.',
                icon: Icons.emergency_outlined,
                actionLabel: 'Kembali ke Beranda',
                onAction: () => context.go(homeRoute),
              );
            }
            return _buildTrackerContent(
              context: context,
              sos: sos,
              siteId: siteId,
              role: role,
              userId: userId,
            );
          },
        ),
      ),
    );
  }

  Widget _buildTrackerContent({
    required BuildContext context,
    required SosEvent sos,
    required String siteId,
    required SiteRole role,
    required String userId,
  }) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final enableTiles = ref.watch(mapNetworkTilesEnabledProvider);
    final point = LatLng(sos.latitude, sos.longitude);
    final canCancel =
        sos.isActive && (sos.reporterId == userId || role == SiteRole.admin);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        88,
      ),
      children: [
        Card(
          color: sos.isActive ? tokens.statusEmergencyTint : tokens.surface,
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: CivicTokens.spaceSm,
                  runSpacing: CivicTokens.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(sos.category.labelId, style: textTheme.headlineMedium),
                    if (sos.isEscalated)
                      const StatusBadge.custom(
                        label: 'Dieskalasi',
                        icon: Icons.notification_important_outlined,
                        tone: StatusTone.rejected,
                        compact: true,
                      ),
                  ],
                ),
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  'Pelapor: ${sos.reporterName ?? 'Warga Wilayah'}${sos.addressNote.isNotEmpty ? ' · ${sos.addressNote}' : ''}',
                  style: textTheme.bodyMedium,
                ),
                if (sos.note.trim().isNotEmpty) ...[
                  const SizedBox(height: CivicTokens.spaceXs),
                  Text('Catatan: ${sos.note}', style: textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        ClipRRect(
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: SizedBox(
            height: 200,
            child: ColoredBox(
              color: tokens.surfaceSubtle,
              child: FlutterMap(
                options: MapOptions(initialCenter: point, initialZoom: 17),
                children: [
                  if (enableTiles)
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'id.rondadigital.ronda_app',
                    ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 44,
                        height: 44,
                        child: Icon(
                          Icons.emergency_rounded,
                          color: tokens.statusEmergency,
                          size: 38,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        ForensicStrip(
          title: 'Kronologi & Koordinat SOS',
          layout: ForensicStripLayout.table,
          entries: [
            ForensicEntry(
              label: 'Koordinat Kejadian',
              value: ForensicStrip.formatCoordinates(sos.latitude, sos.longitude),
            ),
            ForensicEntry(
              label: 'Waktu Dipicu',
              value: formatForensicWibDateTime(sos.triggeredAt),
            ),
            if (sos.acknowledgedAt != null)
              ForensicEntry(
                label: 'Ditanggapi (${sos.responderName ?? 'Petugas'})',
                value: formatForensicWibDateTime(sos.acknowledgedAt!),
              ),
            if (sos.onSceneAt != null)
              ForensicEntry(
                label: 'Tiba di Lokasi',
                value: formatForensicWibDateTime(sos.onSceneAt!),
              ),
            if (sos.resolvedAt != null)
              ForensicEntry(
                label: 'Diselesaikan',
                value: formatForensicWibDateTime(sos.resolvedAt!),
              ),
            if (sos.resolutionNote != null && sos.resolutionNote!.isNotEmpty)
              ForensicEntry(
                label: 'Catatan Penanganan',
                value: sos.resolutionNote!,
              ),
            if (sos.cancelReason != null && sos.cancelReason!.isNotEmpty)
              ForensicEntry(
                label: 'Alasan Pembatalan',
                value: sos.cancelReason!,
              ),
          ],
        ),
        if (sos.isActive) ...[
          const SizedBox(height: CivicTokens.spaceLg),
          if (role.isStaff) ...[
            if (sos.status == SosStatus.open)
              FilledButton.icon(
                onPressed: _isBusy
                    ? null
                    : () => _runAction(
                        () => ref
                            .read(sosActionControllerProvider.notifier)
                            .acknowledgeSos(siteId: siteId, sosId: sos.id),
                        'Status diperbarui: Menuju Lokasi.',
                      ),
                icon: const Icon(Icons.directions_run_rounded),
                label: const Text('Tanggapi (Menuju Lokasi)'),
              ),
            if (sos.status == SosStatus.acknowledged)
              FilledButton.icon(
                onPressed: _isBusy
                    ? null
                    : () => _runAction(
                        () => ref
                            .read(sosActionControllerProvider.notifier)
                            .markOnScene(siteId: siteId, sosId: sos.id),
                        'Status diperbarui: Tiba di Lokasi.',
                      ),
                icon: const Icon(Icons.location_on_outlined),
                label: const Text('Tandai Di Lokasi'),
              ),
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: _isBusy
                  ? null
                  : () async {
                      final note = await _promptNote(
                        title: 'Selesaikan Penanganan SOS',
                        label: 'Ringkasan penanganan di lapangan',
                        confirmLabel: 'Tandai Selesai',
                      );
                      if (note == null) return;
                      await _runAction(
                        () => ref
                            .read(sosActionControllerProvider.notifier)
                            .resolveSos(
                              siteId: siteId,
                              sosId: sos.id,
                              resolutionNote: note,
                            ),
                        'Insiden SOS ditandai selesai.',
                      );
                    },
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Selesai'),
            ),
          ],
          if (canCancel) ...[
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: _isBusy
                  ? null
                  : () async {
                      final reason = await _promptNote(
                        title: 'Batalkan SOS (False Alarm)',
                        label: 'Alasan pembatalan alarm',
                        confirmLabel: 'Konfirmasi Batal',
                      );
                      if (reason == null) return;
                      await _runAction(
                        () => ref
                            .read(sosActionControllerProvider.notifier)
                            .cancelFalseAlarm(
                              siteId: siteId,
                              sosId: sos.id,
                              cancelReason: reason,
                            ),
                        'Alarm SOS dibatalkan sebagai false alarm.',
                      );
                    },
              icon: Icon(
                Icons.cancel_outlined,
                color: tokens.statusEmergencyText,
              ),
              label: Text(
                'Batal False Alarm',
                style: TextStyle(color: tokens.statusEmergencyText),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _SosNotePromptDialog extends StatefulWidget {
  const _SosNotePromptDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
  });

  final String title;
  final String label;
  final String confirmLabel;

  @override
  State<_SosNotePromptDialog> createState() => _SosNotePromptDialogState();
}

class _SosNotePromptDialogState extends State<_SosNotePromptDialog> {
  final _ctrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        maxLines: 3,
        autofocus: true,
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (_ctrl.text.trim().length < 5) {
              setState(() => _errorText = 'Catatan minimal 5 karakter.');
              return;
            }
            Navigator.of(context).pop(_ctrl.text.trim());
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
