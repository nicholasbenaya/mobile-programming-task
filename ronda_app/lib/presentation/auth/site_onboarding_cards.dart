import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Compact card for creating a new site or joining via invite code on SiteOnboardingScreen.
class OnboardingAddOrJoinCard extends StatelessWidget {
  const OnboardingAddOrJoinCard({
    super.key,
    required this.onCreateSite,
    required this.onJoinByCode,
  });

  final VoidCallback onCreateSite;
  final VoidCallback onJoinByCode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tambah atau Gabung Wilayah', style: textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Buat wilayah baru sebagai Admin Wilayah, atau masukkan kode undangan dari pengurus setempat.',
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            FilledButton.icon(
              onPressed: onCreateSite,
              icon: const Icon(Icons.add_location_alt_outlined, size: 18),
              label: const Text('Buat Wilayah Baru'),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: onJoinByCode,
              icon: const Icon(Icons.vpn_key_outlined, size: 18),
              label: const Text('Gabung Pakai Kode Undangan'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive membership card on SiteOnboardingScreen with Wilayah Utama badge & toggle.
class OnboardingSiteMembershipCard extends StatelessWidget {
  const OnboardingSiteMembershipCard({
    super.key,
    required this.item,
    required this.isSelected,
    required this.isDefault,
    required this.onTap,
    this.onToggleDefault,
  });

  final SiteMembershipWithSite item;
  final bool isSelected;
  final bool isDefault;
  final VoidCallback onTap;
  final VoidCallback? onToggleDefault;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final status = item.membership.status;
    final canOpen =
        status == MembershipStatus.active || status == MembershipStatus.pending;

    final statusBadge = switch (status) {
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

    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        side: BorderSide(
          color: isDefault || isSelected
              ? tokens.brandPrimary
              : tokens.borderHairline,
          width: isDefault || isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canOpen ? onTap : null,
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
                        Text(item.site.name, style: textTheme.titleMedium),
                        const SizedBox(height: CivicTokens.spaceXs),
                        Text(
                          '${item.site.siteType.labelId} · ${item.membership.role.labelId}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canOpen)
                    Icon(
                      Icons.chevron_right_rounded,
                      color: tokens.inkSecondary,
                    ),
                ],
              ),
              if (item.site.addressSummary.trim().isNotEmpty) ...[
                const SizedBox(height: CivicTokens.spaceXs),
                Text(
                  item.site.addressSummary,
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceMd),
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceXs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  statusBadge,
                  if (isDefault)
                    const StatusBadge.custom(
                      label: 'Wilayah Utama',
                      icon: Icons.star_rounded,
                      tone: StatusTone.priority,
                      compact: true,
                    ),
                  if (onToggleDefault != null)
                    TextButton.icon(
                      key: ValueKey<String>(
                        'onboarding-default-${item.site.id}',
                      ),
                      onPressed: onToggleDefault,
                      icon: Icon(
                        isDefault
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 16,
                      ),
                      label: Text(isDefault ? 'Hapus Utama' : 'Jadikan Utama'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
