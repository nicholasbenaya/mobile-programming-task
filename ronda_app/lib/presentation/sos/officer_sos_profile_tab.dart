import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/member_profile_panel.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/sos_providers.dart';

enum _OfficerSosSection { sos, profile }

/// Borderless V3 Officer SOS queue, 2-tier backup trigger, and profile switcher.
class OfficerSosProfileTab extends ConsumerStatefulWidget {
  const OfficerSosProfileTab({
    super.key,
    required this.activeMembership,
    this.holdDuration = const Duration(seconds: 3),
  });

  final SiteMembershipWithSite activeMembership;
  final Duration holdDuration;

  @override
  ConsumerState<OfficerSosProfileTab> createState() => _OfficerSosProfileTabState();
}

class _OfficerSosProfileTabState extends ConsumerState<OfficerSosProfileTab> {
  _OfficerSosSection _section = _OfficerSosSection.sos;
  SosCategory _category = SosCategory.darurat;
  SosTier _tier = SosTier.regu;
  bool _isSubmitting = false;

  Future<void> _triggerBackupSos() async {
    final site = widget.activeMembership.site;
    setState(() => _isSubmitting = true);
    try {
      final resolved = await resolveReliableSosCoordinates(
        ref,
        fallbackLatitude: site.centerLat,
        fallbackLongitude: site.centerLng,
      );
      if (!mounted) return;
      final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
        baseAddressNote: 'Bantuan Petugas Patroli',
        usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
      );
      final created = await ref.read(sosActionControllerProvider.notifier).triggerSos(
        siteId: site.id,
        category: _category,
        tier: _tier,
        latitude: resolved.latitude,
        longitude: resolved.longitude,
        addressNote: addressNote,
        note: 'Permintaan bantuan darurat dari petugas di lapangan.',
      );
      if (mounted) context.go(AppRoutes.sosDetail(created.id));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppFailure.fromException(error).message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final site = widget.activeMembership.site;
    final activeSos = ref.watch(activeSosEventsProvider(site.id)).asData?.value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: tokens.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceSm),
            child: SegmentedButton<_OfficerSosSection>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<_OfficerSosSection>(
                  value: _OfficerSosSection.sos,
                  icon: const Icon(Icons.emergency_share_outlined, size: 18),
                  label: Text(activeSos.isEmpty ? 'Panggilan Darurat' : 'Darurat (${activeSos.length})'),
                ),
                const ButtonSegment<_OfficerSosSection>(
                  value: _OfficerSosSection.profile,
                  icon: Icon(Icons.person_outline, size: 18),
                  label: Text('Profil & Tema'),
                ),
              ],
              selected: <_OfficerSosSection>{_section},
              onSelectionChanged: (sel) => setState(() => _section = sel.first),
            ),
          ),
        ),
        Expanded(
          child: _section == _OfficerSosSection.profile
              ? MemberProfilePanel(active: widget.activeMembership, allowUnitEdit: false)
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    CivicTokens.spaceLg,
                    CivicTokens.spaceLg,
                    CivicTokens.spaceLg,
                    MediaQuery.viewPaddingOf(context).bottom + CivicTokens.spaceSection,
                  ),
                  children: [
                    Text('Antrean Darurat Aktif (${activeSos.length})', style: textTheme.titleMedium),
                    const SizedBox(height: CivicTokens.spaceSm),
                    if (activeSos.isEmpty)
                      Material(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                        child: Padding(
                          padding: const EdgeInsets.all(CivicTokens.spaceMd),
                          child: Text(
                            'Tidak ada panggilan darurat aktif di wilayah saat ini.',
                            style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
                          ),
                        ),
                      )
                    else
                      for (final sos in activeSos) ...[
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
                                        '${sos.category.labelId} · ${sos.reporterName ?? 'Warga'}',
                                        style: textTheme.titleMedium?.copyWith(color: tokens.inkPrimary),
                                      ),
                                    ),
                                    StatusBadge.custom(
                                      label: sos.status.labelId,
                                      icon: sos.status.icon,
                                      tone: sos.status.tone,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                if (sos.addressNote.isNotEmpty) ...[
                                  const SizedBox(height: CivicTokens.spaceXs),
                                  Text(
                                    sos.addressNote,
                                    style: textTheme.bodySmall?.copyWith(color: tokens.statusEmergencyText),
                                  ),
                                ],
                                const SizedBox(height: CivicTokens.spaceSm),
                                FilledButton.icon(
                                  onPressed: () {
                                    unawaited(
                                      ref
                                          .read(pushNotificationServiceProvider)
                                          .stopNativeSosSiren(),
                                    );
                                    context.go(AppRoutes.sosDetail(sos.id));
                                  },
                                  icon: const Icon(Icons.directions_run_rounded),
                                  label: const Text('Tanggapi / Buka Pelacak'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: CivicTokens.spaceSm),
                      ],
                    const SizedBox(height: CivicTokens.spaceMd),
                    Material(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                      child: Padding(
                        padding: const EdgeInsets.all(CivicTokens.spaceLg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Minta Bantuan Regu Lain (Darurat)',
                              textAlign: TextAlign.center,
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: CivicTokens.spaceMd),
                            SosHoldButton(
                              onActivated: _triggerBackupSos,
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
                ),
        ),
      ],
    );
  }
}
