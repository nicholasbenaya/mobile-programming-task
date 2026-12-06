import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Borderless V3 2-Tier `Panggilan Darurat` screen for registered or unregistered Residents.
class ResidentHomeSosScreen extends ConsumerStatefulWidget {
  const ResidentHomeSosScreen({
    super.key,
    this.activeMembership,
    this.holdDuration = const Duration(seconds: 3),
  });

  final SiteMembershipWithSite? activeMembership;
  final Duration holdDuration;

  @override
  ConsumerState<ResidentHomeSosScreen> createState() => _ResidentHomeSosScreenState();
}

class _ResidentHomeSosScreenState extends ConsumerState<ResidentHomeSosScreen> {
  final _noteCtrl = TextEditingController();
  SosCategory _category = SosCategory.darurat;
  SosTier _tier = SosTier.regu;
  bool _isSubmitting = false;
  bool _outsideNearbyRange = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerSos() async {
    final active = widget.activeMembership;
    setState(() => _isSubmitting = true);
    try {
      if (active != null) {
        final resolved = await resolveReliableSosCoordinates(
          ref,
          fallbackLatitude: active.site.centerLat,
          fallbackLongitude: active.site.centerLng,
        );
        if (!mounted) return;
        final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
          baseAddressNote: active.membership.unitAddress,
          usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
        );
        final created = await ref.read(sosActionControllerProvider.notifier).triggerSos(
          siteId: active.site.id,
          category: _category,
          tier: _tier,
          latitude: resolved.latitude,
          longitude: resolved.longitude,
          addressNote: addressNote,
          note: _noteCtrl.text.trim(),
        );
        _noteCtrl.clear();
        if (mounted) context.go(AppRoutes.sosDetail(created.id));
      } else {
        final resolved = await resolveReliableSosCoordinates(
          ref,
          fallbackLatitude: -7.25747,
          fallbackLongitude: 112.75209,
        );
        if (!mounted) return;
        final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
          baseAddressNote: '',
          usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
        );
        final created = await ref.read(sosActionControllerProvider.notifier).triggerNearbySos(
          latitude: resolved.latitude,
          longitude: resolved.longitude,
          category: _category,
          tier: _tier,
          addressNote: addressNote,
          note: _noteCtrl.text.trim(),
        );
        _noteCtrl.clear();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Sinyal darurat #${created.id} terkirim ke regu terdekat.')),
          );
        }
      }
    } catch (error) {
      final failure = AppFailure.fromException(error);
      if (mounted) {
        if (failure is NotFoundFailure) {
          setState(() => _outsideNearbyRange = true);
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final active = widget.activeMembership;
    final loc =
        ref.watch(liveLocationProvider).asData?.value ??
        ref.watch(lastKnownLocationProvider);

    if (active == null) {
      final lat = loc?.latitude ?? -7.25747;
      final lng = loc?.longitude ?? 112.75209;
      final nearbyAsync = ref.watch(
        nearbyActiveSitesProvider((latitude: lat, longitude: lng, radiusMeters: 1000)),
      );
      final nearbySites = nearbyAsync.asData?.value ?? const <NearbySiteSummary>[];
      final show110Fallback = _outsideNearbyRange || (nearbyAsync.hasValue && nearbySites.isEmpty);

      return ListView(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        children: [
          if (show110Fallback) ...[
            const Emergency110GuidanceCard(),
            const SizedBox(height: CivicTokens.spaceLg),
          ],
          Material(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Panggilan Darurat Terdekat', textAlign: TextAlign.center, style: textTheme.titleLarge),
                  const SizedBox(height: CivicTokens.spaceXs),
                  Text(
                    nearbySites.isEmpty
                        ? 'Menjangkau regu patroli aktif dalam radius 1 km atau hubungi 110 / 112.'
                        : '${nearbySites.length} wilayah aktif dalam radius 1 km siap menerima panggilan darurat.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                  ),
                  const SizedBox(height: CivicTokens.spaceLg),
                  SosHoldButton(
                    onActivated: _triggerSos,
                    holdDuration: widget.holdDuration,
                    isSubmitting: _isSubmitting,
                    selectedCategory: _category,
                    onCategoryChanged: (c) => setState(() => _category = c),
                    selectedTier: _tier,
                    onTierChanged: (t) => setState(() => _tier = t),
                    showTierSelector: true,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final site = active.site;
    final checkpoints = ref.watch(siteCheckpointsProvider((siteId: site.id, activeOnly: true))).asData?.value ?? const <Checkpoint>[];
    final summaryById = ref.watch(sitePatrolSummaryProvider(site.id)).asData?.value ?? const <String, CheckpointPatrolSummary>{};
    final activeSos = ref.watch(activeSosEventsProvider(site.id)).asData?.value ?? const [];
    final verifiedCheckpoints = checkpoints.where((cp) => (summaryById[cp.id]?.verifiedCount ?? 0) > 0).length;

    return ListView(
      padding: const EdgeInsets.all(CivicTokens.spaceLg),
      children: [
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.shield_outlined, color: tokens.statusVerified),
                    const SizedBox(width: CivicTokens.spaceSm),
                    Expanded(child: Text('Status Keamanan ${site.name}', style: textTheme.titleMedium)),
                  ],
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                Text(
                  checkpoints.isEmpty
                      ? 'Belum ada pos patroli aktif yang terdaftar pada wilayah ini.'
                      : '$verifiedCheckpoints dari ${checkpoints.length} pos patroli terverifikasi dalam 24 jam terakhir.',
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        if (activeSos.isNotEmpty) ...[
          const SizedBox(height: CivicTokens.spaceMd),
          Material(
            color: tokens.statusEmergencyTint,
            borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'SOS Aktif: ${activeSos.first.category.labelId}',
                          style: textTheme.titleMedium?.copyWith(color: tokens.statusEmergencyText),
                        ),
                      ),
                      StatusBadge.custom(
                        label: activeSos.first.status.labelId,
                        icon: activeSos.first.status.icon,
                        tone: activeSos.first.status.tone,
                        compact: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  FilledButton.icon(
                    onPressed: () {
                      unawaited(
                        ref
                            .read(pushNotificationServiceProvider)
                            .stopNativeSosSiren(),
                      );
                      context.go(AppRoutes.sosDetail(activeSos.first.id));
                    },
                    icon: const Icon(Icons.track_changes_outlined),
                    label: const Text('Buka Pelacak SOS'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: CivicTokens.spaceLg),
        Material(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Panggilan Darurat Wilayah', textAlign: TextAlign.center, style: textTheme.titleLarge),
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  'Pilih tingkat darurat, lalu tahan tombol merah selama 3 detik.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                ),
                const SizedBox(height: CivicTokens.spaceLg),
                SosHoldButton(
                  onActivated: _triggerSos,
                  holdDuration: widget.holdDuration,
                  isSubmitting: _isSubmitting,
                  selectedCategory: _category,
                  onCategoryChanged: (c) => setState(() => _category = c),
                  selectedTier: _tier,
                  onTierChanged: (t) => setState(() => _tier = t),
                  showTierSelector: true,
                ),
                const SizedBox(height: CivicTokens.spaceLg),
                TextField(
                  controller: _noteCtrl,
                  enabled: !_isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Singkat Lokasi (Opsional)',
                    hintText: 'Contoh: Depan pagar rumah blok C4',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
