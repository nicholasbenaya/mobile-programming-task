import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';

/// Role-aware active SOS controls separating self-reported Staff caller UX from responder UX.
class SosTrackerActionPanel extends StatelessWidget {
  const SosTrackerActionPanel({
    super.key,
    required this.sos,
    required this.role,
    required this.currentUserId,
    required this.isBusy,
    required this.onAcknowledge,
    required this.onMarkOnScene,
    required this.onResolve,
    required this.onBroadcastResidents,
    required this.onCancelFalseAlarm,
  });

  final SosEvent sos;
  final SiteRole role;
  final String currentUserId;
  final bool isBusy;
  final VoidCallback onAcknowledge;
  final VoidCallback onMarkOnScene;
  final VoidCallback onResolve;
  final VoidCallback onBroadcastResidents;
  final VoidCallback onCancelFalseAlarm;

  Widget _broadcastControl(CivicTokens tokens) {
    if (!sos.isBroadcastToResidents) {
      return OutlinedButton.icon(
        onPressed: isBusy ? null : onBroadcastResidents,
        icon: Icon(Icons.campaign_outlined, color: tokens.statusEmergencyText),
        label: Text(
          'Siarkan ke Warga 200 m',
          style: TextStyle(color: tokens.statusEmergencyText),
        ),
      );
    }
    return const Align(
      alignment: Alignment.centerLeft,
      child: StatusBadge.custom(
        label: 'Siaran Warga 200 m Aktif',
        icon: Icons.campaign_outlined,
        tone: StatusTone.rejected,
        compact: true,
      ),
    );
  }

  Widget _cancelButton(CivicTokens tokens, {required String label}) =>
      OutlinedButton.icon(
        onPressed: isBusy ? null : onCancelFalseAlarm,
        icon: Icon(Icons.cancel_outlined, color: tokens.statusEmergencyText),
        label: Text(label, style: TextStyle(color: tokens.statusEmergencyText)),
      );

  @override
  Widget build(BuildContext context) {
    if (!sos.isActive) return const SizedBox.shrink();
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isSelfReported = sos.reporterId == currentUserId;

    if (role.isStaff && isSelfReported) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              side: BorderSide(color: tokens.borderHairline),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.support_agent_rounded,
                    color: tokens.brandPrimary,
                    size: 22,
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: Text(
                      'Sinyal darurat Anda telah dikirim ke rekan petugas jaga dan pengurus wilayah. Menunggu respons rekan jaga.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.inkPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: CivicTokens.spaceMd),
          _cancelButton(tokens, label: 'Batalkan (Salah Pencet)'),
          const SizedBox(height: CivicTokens.spaceSm),
          _broadcastControl(tokens),
          const SizedBox(height: CivicTokens.spaceLg),
          Material(
            color: tokens.surfaceSubtle,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              side: BorderSide(color: tokens.borderHairline),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Penanganan Mandiri (Cadangan)',
                    style: textTheme.labelLarge,
                  ),
                  const SizedBox(height: CivicTokens.spaceXs),
                  Text(
                    'Gunakan opsi ini jika kondisi sudah teratasi atau belum ada rekan jaga lain yang merespons.',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  OutlinedButton.icon(
                    onPressed: isBusy ? null : onResolve,
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Tangani / Selesaikan Sendiri'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final canCancel = isSelfReported || role == SiteRole.admin;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (role.isStaff) ...[
          if (sos.status == SosStatus.open)
            FilledButton.icon(
              onPressed: isBusy ? null : onAcknowledge,
              icon: const Icon(Icons.directions_run_rounded),
              label: const Text('Tanggapi & Menuju Lokasi'),
            ),
          if (sos.status == SosStatus.acknowledged)
            FilledButton.icon(
              onPressed: isBusy ? null : onMarkOnScene,
              icon: const Icon(Icons.location_on_outlined),
              label: const Text('Tandai Saya Sudah di Lokasi'),
            ),
          if (sos.status == SosStatus.onScene)
            FilledButton.icon(
              onPressed: isBusy ? null : onResolve,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Selesaikan SOS'),
            ),
          const SizedBox(height: CivicTokens.spaceSm),
          _broadcastControl(tokens),
          if (sos.status == SosStatus.open ||
              sos.status == SosStatus.acknowledged) ...[
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: isBusy ? null : onResolve,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Selesaikan SOS'),
            ),
          ],
        ],
        if (canCancel) ...[
          if (role.isStaff) const SizedBox(height: CivicTokens.spaceSm),
          _cancelButton(tokens, label: 'Batalkan Panggilan Darurat'),
        ],
      ],
    );
  }
}
