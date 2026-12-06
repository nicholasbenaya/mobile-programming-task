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
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Opens a full 2-Tier 3-second-hold emergency SOS sheet for Officer and Admin roles.
Future<void> showSosEmergencyTriggerSheet(
  BuildContext context, {
  required SiteMembershipWithSite activeMembership,
}) {
  final tokens = context.civicTokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: tokens.surfaceElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(CivicTokens.radiusSheet),
      ),
    ),
    builder: (sheetContext) {
      final viewInsets = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          CivicTokens.spaceLg,
          CivicTokens.spaceMd,
          CivicTokens.spaceLg,
          CivicTokens.spaceXl + viewInsets,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderInteractive.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Panggilan Darurat SOS',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup lembar SOS',
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            SosEmergencyTriggerCard(
              activeMembership: activeMembership,
              inBottomSheet: true,
              showCardChrome: false,
            ),
          ],
        ),
      );
    },
  );
}

/// Compact 1-row emergency SOS bar placed below the Hero on Officer and Admin Home screens.
class CompactSosEmergencyBar extends StatelessWidget {
  const CompactSosEmergencyBar({
    super.key,
    required this.onTriggerTap,
    this.subtitle = 'Darurat petugas jaga atau siaran warga 200 m',
  });

  final VoidCallback onTriggerTap;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: tokens.statusEmergencyTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        side: BorderSide(color: tokens.statusEmergency.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTriggerTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: CivicTokens.spaceMd,
            vertical: CivicTokens.spaceSm,
          ),
          child: Row(
            children: [
              Icon(
                Icons.emergency_share_rounded,
                size: 22,
                color: tokens.statusEmergencyText,
              ),
              const SizedBox(width: CivicTokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Panggilan Darurat SOS',
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.statusEmergencyText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: CivicTokens.spaceSm),
              FilledButton(
                onPressed: onTriggerTap,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.statusEmergency,
                  foregroundColor: tokens.onStatusEmergency,
                  minimumSize: const Size(84, CivicTokens.minCompactTapTarget),
                  padding: const EdgeInsets.symmetric(
                    horizontal: CivicTokens.spaceMd,
                    vertical: CivicTokens.spaceSm,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      CivicTokens.radiusControl,
                    ),
                  ),
                ),
                child: const Text('Picu SOS'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable 2-Tier (`SosTier.regu` / `SosTier.massal`) + category + 3-second-hold SOS card.
class SosEmergencyTriggerCard extends ConsumerStatefulWidget {
  const SosEmergencyTriggerCard({
    super.key,
    required this.activeMembership,
    this.inBottomSheet = false,
    this.showCardChrome = true,
    this.title = 'Bantuan Darurat Wilayah',
    this.subtitle =
        'Pilih jangkauan peringatan, kategori kejadian, lalu tahan tombol merah 3 detik.',
  });

  final SiteMembershipWithSite activeMembership;
  final bool inBottomSheet;
  final bool showCardChrome;
  final String title;
  final String subtitle;

  @override
  ConsumerState<SosEmergencyTriggerCard> createState() =>
      _SosEmergencyTriggerCardState();
}

class _SosEmergencyTriggerCardState
    extends ConsumerState<SosEmergencyTriggerCard> {
  SosCategory _category = SosCategory.darurat;
  SosTier _tier = SosTier.regu;
  bool _isSubmitting = false;

  Future<void> _triggerSos() async {
    if (_isSubmitting) return;
    final site = widget.activeMembership.site;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() => _isSubmitting = true);
    try {
      final resolved = await resolveReliableSosCoordinates(
        ref,
        fallbackLatitude: site.centerLat,
        fallbackLongitude: site.centerLng,
      );
      if (!mounted) return;
      final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
        baseAddressNote: widget.activeMembership.membership.unitAddress,
        usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
      );
      final created = await ref
          .read(sosActionControllerProvider.notifier)
          .triggerSos(
            siteId: site.id,
            category: _category,
            tier: _tier,
            latitude: resolved.latitude,
            longitude: resolved.longitude,
            addressNote: addressNote,
          );
      unawaited(ref.read(pushNotificationServiceProvider).stopNativeSosSiren());
      if (!mounted) return;
      if (widget.inBottomSheet && navigator.canPop()) {
        navigator.pop();
      }
      if (router != null) {
        router.push(AppRoutes.sosDetail(created.id));
      } else {
        navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => SosDetailTrackerScreen(sosId: created.id),
          ),
        );
      }
    } catch (error) {
      messenger?.showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showCardChrome) ...[
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: CivicTokens.spaceXs),
        ],
        Text(
          widget.subtitle,
          textAlign: widget.showCardChrome ? TextAlign.center : TextAlign.start,
          style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
        SosHoldButton(
          onActivated: _triggerSos,
          isSubmitting: _isSubmitting,
          selectedCategory: _category,
          onCategoryChanged: (value) => setState(() => _category = value),
          selectedTier: _tier,
          onTierChanged: (value) => setState(() => _tier = value),
          showTierSelector: true,
        ),
      ],
    );

    if (!widget.showCardChrome) return content;
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        side: BorderSide(color: tokens.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: content,
      ),
    );
  }
}
