import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/create_site_screen.dart';
import 'package:ronda_app/presentation/auth/join_site_sheet.dart';
import 'package:ronda_app/presentation/auth/site_onboarding_screen.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Opens the quick site switcher & default-site pin sheet from RoleShell or Profil tab.
Future<void> showSiteQuickSwitcherSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(CivicTokens.radiusSheet),
      ),
    ),
    builder: (_) => const SiteQuickSwitcherSheet(),
  );
}

/// Bottom sheet showing user sites, 1-tap default pin, and join/create/manage actions.
class SiteQuickSwitcherSheet extends ConsumerWidget {
  const SiteQuickSwitcherSheet({super.key});

  void _openJoinSheet(BuildContext context) {
    final rootNav = Navigator.of(context);
    rootNav.pop();
    showModalBottomSheet<void>(
      context: rootNav.context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const JoinSiteSheet(),
    );
  }

  void _openRoute(BuildContext context, String route, Widget fallbackScreen) {
    final router = GoRouter.maybeOf(context);
    final nav = Navigator.of(context);
    nav.pop();
    if (router != null) {
      router.push(route);
    } else {
      nav.push<void>(MaterialPageRoute<void>(builder: (_) => fallbackScreen));
    }
  }

  Future<void> _selectSite(
    BuildContext context,
    WidgetRef ref,
    SiteMembershipWithSite item,
  ) async {
    final router = GoRouter.maybeOf(context);
    final nav = Navigator.of(context);
    if (item.membership.isActive) {
      await ref
          .read(userSitePreferencesProvider.notifier)
          .selectActiveSite(item.site.id);
      if (nav.mounted) nav.pop();
      router?.go(AppRoutes.homeForRole(item.membership.role));
    } else if (item.membership.isPending) {
      if (nav.mounted) nav.pop();
      router?.go(AppRoutes.residentHome);
    }
  }

  Future<void> _toggleDefault(
    BuildContext context,
    WidgetRef ref,
    SiteMembershipWithSite item,
    bool isCurrentlyDefault,
  ) async {
    final nextId = isCurrentlyDefault ? null : item.site.id;
    await ref.read(userSitePreferencesProvider.notifier).setDefaultSite(nextId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextId != null
              ? '${item.site.name} dijadikan wilayah utama.'
              : 'Pengaturan wilayah utama dilepas.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final sites = ref.watch(mySitesProvider).asData?.value ?? const [];
    final active = ref.watch(activeMembershipProvider);
    final defaultSiteId = ref.watch(effectiveDefaultSiteIdProvider);
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceMd,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg + bottomPad,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Pilih & Atur Wilayah', style: textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                'Ketuk wilayah untuk berpindah, atau tekan bintang untuk menetapkan wilayah utama saat aplikasi dibuka.',
                style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              if (sites.isEmpty)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.surfaceNested,
                    borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceLg),
                    child: Text(
                      'Belum ada wilayah terdaftar. Gabung menggunakan kode undangan atau buat wilayah baru.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ),
                )
              else
                for (final item in sites) ...[
                  _QuickSwitcherSiteTile(
                    item: item,
                    isActiveSelected: active?.site.id == item.site.id,
                    isDefault: defaultSiteId == item.site.id,
                    onTap: () => _selectSite(context, ref, item),
                    onToggleDefault: item.membership.isActive
                        ? () => _toggleDefault(
                              context,
                              ref,
                              item,
                              defaultSiteId == item.site.id,
                            )
                        : null,
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                ],
              const SizedBox(height: CivicTokens.spaceMd),
              const Divider(),
              const SizedBox(height: CivicTokens.spaceMd),
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _openJoinSheet(context),
                    icon: const Icon(Icons.vpn_key_outlined, size: 18),
                    label: const Text('Gabung Kode Undangan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openRoute(
                      context,
                      AppRoutes.createSite,
                      const CreateSiteScreen(),
                    ),
                    icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                    label: const Text('Buat Wilayah Baru'),
                  ),
                  TextButton.icon(
                    onPressed: () => _openRoute(
                      context,
                      AppRoutes.onboarding,
                      const SiteOnboardingScreen(),
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Kelola Semua Wilayah'),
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

class _QuickSwitcherSiteTile extends StatelessWidget {
  const _QuickSwitcherSiteTile({
    required this.item,
    required this.isActiveSelected,
    required this.isDefault,
    required this.onTap,
    required this.onToggleDefault,
  });

  final SiteMembershipWithSite item;
  final bool isActiveSelected;
  final bool isDefault;
  final VoidCallback onTap;
  final VoidCallback? onToggleDefault;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final canTap = item.membership.isActive || item.membership.isPending;

    return Material(
      color: isActiveSelected ? tokens.surfaceNested : tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        side: BorderSide(
          color: isActiveSelected ? tokens.brandPrimary : tokens.borderHairline,
          width: isActiveSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canTap ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceMd),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isActiveSelected) ...[
                          Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: tokens.statusVerified,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            item.site.name,
                            style: textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.site.siteType.labelId} · ${item.membership.role.labelId}',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                    if (item.membership.isPending) ...[
                      const SizedBox(height: CivicTokens.spaceXs),
                      const StatusBadge.custom(
                        label: 'Menunggu Persetujuan',
                        icon: Icons.hourglass_top_rounded,
                        tone: StatusTone.flagged,
                        compact: true,
                      ),
                    ],
                  ],
                ),
              ),
              if (onToggleDefault != null)
                TextButton.icon(
                  key: ValueKey<String>('quick-switcher-star-${item.site.id}'),
                  onPressed: onToggleDefault,
                  icon: Icon(
                    isDefault ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 18,
                    color: isDefault
                        ? tokens.accentOperational
                        : tokens.inkSecondary,
                  ),
                  label: Text(isDefault ? 'Utama' : 'Jadikan Utama'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
