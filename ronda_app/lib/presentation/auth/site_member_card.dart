import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Borderless V3 card displaying the site invite code with copy and regenerate actions.
class SiteInviteCodeCard extends StatelessWidget {
  const SiteInviteCodeCard({
    super.key,
    required this.inviteCode,
    required this.onCopy,
    required this.onRegenerate,
  });

  final String inviteCode;
  final VoidCallback onCopy;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Kode Undangan Wilayah', style: textTheme.titleLarge),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Bagikan kode ini agar petugas dan warga dapat mengajukan bergabung.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surfaceSubtle,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CivicTokens.spaceLg,
                  vertical: CivicTokens.spaceMd,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        inviteCode,
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.8,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Salin kode undangan',
                      onPressed: onCopy,
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            OutlinedButton.icon(
              onPressed: onRegenerate,
              icon: const Icon(Icons.autorenew_rounded),
              label: const Text('Buat Kode Undangan Baru'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Borderless V3 member card for Admin approval with initial role picker (`Warga / Petugas / Admin`).
class SiteMemberManagementCard extends StatefulWidget {
  const SiteMemberManagementCard({
    super.key,
    required this.detail,
    required this.isSelf,
    required this.onApprove,
    required this.onReject,
    required this.onChangeRole,
    required this.onToggleSuspend,
  });

  final SiteMemberDetail detail;
  final bool isSelf;
  final ValueChanged<SiteRole> onApprove;
  final VoidCallback onReject;
  final ValueChanged<SiteRole> onChangeRole;
  final VoidCallback onToggleSuspend;

  @override
  State<SiteMemberManagementCard> createState() =>
      _SiteMemberManagementCardState();
}

class _SiteMemberManagementCardState extends State<SiteMemberManagementCard> {
  late SiteRole _approvalRole;

  @override
  void initState() {
    super.initState();
    _approvalRole = widget.detail.membership.role;
  }

  @override
  void didUpdateWidget(covariant SiteMemberManagementCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail.membership.id != widget.detail.membership.id) {
      _approvalRole = widget.detail.membership.role;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final detail = widget.detail;
    final membership = detail.membership;
    final statusBadge = switch (membership.status) {
      MembershipStatus.active => const StatusBadge.custom(
        label: 'Aktif',
        icon: Icons.check_circle_outline,
        tone: StatusTone.verified,
        compact: true,
      ),
      MembershipStatus.pending => const StatusBadge.custom(
        label: 'Menunggu Persetujuan',
        icon: Icons.hourglass_top_rounded,
        tone: StatusTone.flagged,
        compact: true,
      ),
      MembershipStatus.suspended => const StatusBadge.custom(
        label: 'Ditangguhkan',
        icon: Icons.block_rounded,
        tone: StatusTone.rejected,
        compact: true,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(detail.profile.fullName, style: textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        detail.profile.phoneWhatsapp,
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.inkSecondary,
                        ),
                      ),
                      if (membership.unitAddress.trim().isNotEmpty)
                        Text(
                          'Unit: ${membership.unitAddress}',
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: CivicTokens.spaceSm),
                Flexible(child: statusBadge),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            if (membership.isPending) ...[
              DropdownButtonFormField<SiteRole>(
                initialValue: _approvalRole,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Peran Awal Saat Disetujui',
                  isDense: true,
                ),
                items: SiteRole.values
                    .map(
                      (role) => DropdownMenuItem<SiteRole>(
                        value: role,
                        child: Text(role.labelId),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (role) {
                  if (role != null) {
                    setState(() => _approvalRole = role);
                  }
                },
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onReject,
                      child: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => widget.onApprove(_approvalRole),
                      child: const Text('Setujui'),
                    ),
                  ),
                ],
              ),
            ] else if (!widget.isSelf)
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<SiteRole>(
                      initialValue: membership.role,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Peran',
                        isDense: true,
                      ),
                      items: SiteRole.values
                          .map(
                            (role) => DropdownMenuItem<SiteRole>(
                              value: role,
                              child: Text(role.labelId),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (role) {
                        if (role != null && role != membership.role) {
                          widget.onChangeRole(role);
                        }
                      },
                    ),
                  ),
                  OutlinedButton(
                    onPressed: widget.onToggleSuspend,
                    child: Text(
                      membership.status == MembershipStatus.suspended
                          ? 'Aktifkan'
                          : 'Tangguhkan',
                    ),
                  ),
                ],
              )
            else
              Text(
                'Peran Anda: ${membership.role.labelId}',
                style: textTheme.bodySmall?.copyWith(
                  color: tokens.inkSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
