import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Resident Beranda & SOS tab: real 24-hour patrol reassurance + 3-second hold SOS trigger.
class ResidentHomeSosScreen extends ConsumerStatefulWidget {
  const ResidentHomeSosScreen({
    super.key,
    required this.activeMembership,
    this.holdDuration = const Duration(seconds: 3),
  });

  final SiteMembershipWithSite activeMembership;
  final Duration holdDuration;

  @override
  ConsumerState<ResidentHomeSosScreen> createState() =>
      _ResidentHomeSosScreenState();
}

class _ResidentHomeSosScreenState extends ConsumerState<ResidentHomeSosScreen> {
  final _noteCtrl = TextEditingController();
  SosCategory _category = SosCategory.darurat;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerSos() async {
    final site = widget.activeMembership.site;
    final membership = widget.activeMembership.membership;
    final location = ref.read(liveLocationProvider).asData?.value;

    setState(() => _isSubmitting = true);
    try {
      final created = await ref
          .read(sosActionControllerProvider.notifier)
          .triggerSos(
            siteId: site.id,
            category: _category,
            latitude: location?.latitude ?? site.centerLat,
            longitude: location?.longitude ?? site.centerLng,
            addressNote: membership.unitAddress,
            note: _noteCtrl.text.trim(),
          );
      _noteCtrl.clear();
      if (!mounted) return;
      context.go(AppRoutes.sosDetail(created.id));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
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
    final site = widget.activeMembership.site;
    final checkpoints =
        ref
            .watch(siteCheckpointsProvider((siteId: site.id, activeOnly: true)))
            .asData
            ?.value ??
        const <Checkpoint>[];
    final summaryById =
        ref.watch(sitePatrolSummaryProvider(site.id)).asData?.value ??
        const <String, CheckpointPatrolSummary>{};
    final activeSos =
        ref.watch(activeSosEventsProvider(site.id)).asData?.value ?? const [];

    final verifiedCheckpoints = checkpoints
        .where((cp) => (summaryById[cp.id]?.verifiedCount ?? 0) > 0)
        .length;

    return ListView(
      padding: const EdgeInsets.all(CivicTokens.spaceLg),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(CivicTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.shield_outlined, color: tokens.statusVerified),
                    const SizedBox(width: CivicTokens.spaceSm),
                    Expanded(
                      child: Text(
                        'Status Keamanan ${site.name}',
                        style: textTheme.titleMedium,
                      ),
                    ),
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
          Card(
            color: tokens.statusEmergencyTint,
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
                          style: textTheme.titleMedium?.copyWith(
                            color: tokens.statusEmergencyText,
                          ),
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
                    onPressed: () =>
                        context.go(AppRoutes.sosDetail(activeSos.first.id)),
                    icon: const Icon(Icons.track_changes_outlined),
                    label: const Text('Buka Pelacak SOS'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: CivicTokens.spaceLg),
        Card(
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
                  'Pilih kategori jika sempat, lalu tahan tombol merah selama 3 detik untuk membunyikan alarm di perangkat petugas jaga.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceLg),
                SosHoldButton(
                  onActivated: _triggerSos,
                  holdDuration: widget.holdDuration,
                  isSubmitting: _isSubmitting,
                  selectedCategory: _category,
                  onCategoryChanged: (c) => setState(() => _category = c),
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
