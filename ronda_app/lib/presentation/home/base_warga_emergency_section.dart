import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/reports/empty_house_form_sheet.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Base Warga 2-Tier SOS trigger and personal citizen service actions available to ALL roles.
class BaseWargaEmergencySection extends ConsumerStatefulWidget {
  const BaseWargaEmergencySection({
    super.key,
    required this.activeMembership,
    required this.ownEmptyHouse,
    this.reportPhotoPicker,
  });

  final SiteMembershipWithSite activeMembership;
  final EmptyHouseWatch? ownEmptyHouse;
  final ReportPhotoPicker? reportPhotoPicker;

  @override
  ConsumerState<BaseWargaEmergencySection> createState() =>
      _BaseWargaEmergencySectionState();
}

class _BaseWargaEmergencySectionState
    extends ConsumerState<BaseWargaEmergencySection> {
  SosTier _sosTier = SosTier.regu;
  SosCategory _sosCategory = SosCategory.darurat;
  bool _isTriggeringSos = false;

  Site get _site => widget.activeMembership.site;

  void _showSnack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _triggerSos() async {
    setState(() => _isTriggeringSos = true);
    try {
      final resolved = await resolveReliableSosCoordinates(
        ref,
        fallbackLatitude: _site.centerLat,
        fallbackLongitude: _site.centerLng,
      );
      if (!mounted) return;
      final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
        baseAddressNote: widget.activeMembership.membership.unitAddress,
        usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
      );
      final created = await ref
          .read(sosActionControllerProvider.notifier)
          .triggerSos(
            siteId: _site.id,
            category: _sosCategory,
            tier: _sosTier,
            latitude: resolved.latitude,
            longitude: resolved.longitude,
            addressNote: addressNote,
          );
      if (!mounted) return;
      if (GoRouter.maybeOf(context) != null) {
        context.go(AppRoutes.sosDetail(created.id));
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => SosDetailTrackerScreen(sosId: created.id),
          ),
        );
      }
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isTriggeringSos = false);
    }
  }

  Future<void> _openCreateReport() async {
    final created = await showModalBottomSheet<IncidentReport>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => IncidentReportFormSheet(
        site: _site,
        photoPicker: widget.reportPhotoPicker,
      ),
    );
    if (created != null && mounted) {
      ref.invalidate(incidentReportsProvider(ReportQueryKey(siteId: _site.id)));
      _showSnack('Laporan lingkungan berhasil dikirim.');
    }
  }

  Future<void> _openEmptyHouseForm() async {
    final created = await showModalBottomSheet<EmptyHouseWatch>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          EmptyHouseFormSheet(activeMembership: widget.activeMembership),
    );
    if (created != null && mounted) {
      ref.invalidate(emptyHouseWatchesProvider(_site.id));
      _showSnack(
        'Pengajuan titip rumah kosong dikirim dan menunggu persetujuan pengurus.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final ownWatch = widget.ownEmptyHouse;

    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Bantuan Darurat Wilayah',
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Pilih tingkat darurat lalu tahan tombol merah selama 3 detik untuk mengirim sinyal SOS.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            SosHoldButton(
              onActivated: _triggerSos,
              isSubmitting: _isTriggeringSos,
              showTierSelector: true,
              selectedTier: _sosTier,
              onTierChanged: (tier) => setState(() => _sosTier = tier),
              selectedCategory: _sosCategory,
              onCategoryChanged: (cat) => setState(() => _sosCategory = cat),
            ),
            const SizedBox(height: CivicTokens.spaceLg),
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surfaceSubtle,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Layanan Warga Wilayah',
                      style: textTheme.titleSmall,
                    ),
                    if (ownWatch != null) ...[
                      const SizedBox(height: CivicTokens.spaceSm),
                      Wrap(
                        spacing: CivicTokens.spaceSm,
                        runSpacing: CivicTokens.spaceXs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(
                            Icons.home_work_outlined,
                            size: 16,
                            color: tokens.brandPrimary,
                          ),
                          Text(
                            'Titip Rumah Saya: ${ownWatch.houseLabel}',
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.inkSecondary,
                            ),
                          ),
                          StatusBadge.custom(
                            label: ownWatch.status.labelId,
                            icon: ownWatch.status.icon,
                            tone: ownWatch.status.tone,
                            compact: true,
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: CivicTokens.spaceSm),
                    Wrap(
                      spacing: CivicTokens.spaceSm,
                      runSpacing: CivicTokens.spaceSm,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _openCreateReport,
                          icon: const Icon(Icons.add_circle_outline, size: 18),
                          label: const Text('+ Buat Laporan'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _openEmptyHouseForm,
                          icon: const Icon(Icons.home_work_outlined, size: 18),
                          label: const Text('Titip Rumah'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
