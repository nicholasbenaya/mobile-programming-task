import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/create_site_screen.dart';
import 'package:ronda_app/presentation/auth/join_site_sheet.dart';
import 'package:ronda_app/presentation/auth/site_onboarding_cards.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Multi-tenant site selector & onboarding hub with Wilayah Anda on top and Logout at bottom.
class SiteOnboardingScreen extends ConsumerStatefulWidget {
  const SiteOnboardingScreen({super.key});

  @override
  ConsumerState<SiteOnboardingScreen> createState() =>
      _SiteOnboardingScreenState();
}

class _SiteOnboardingScreenState extends ConsumerState<SiteOnboardingScreen> {
  bool _setTappedAsDefault = true;

  Future<void> _openJoinSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const JoinSiteSheet(),
    );
  }

  void _openCreateSite(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(AppRoutes.createSite);
    } else {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const CreateSiteScreen()),
      );
    }
  }

  Future<void> _handleSiteTap(
    SiteMembershipWithSite item, {
    required bool shouldApplyDefault,
  }) async {
    final router = GoRouter.maybeOf(context);
    final prefsNotifier = ref.read(userSitePreferencesProvider.notifier);

    if (item.membership.isActive) {
      if (shouldApplyDefault) {
        await prefsNotifier.setDefaultSite(item.site.id);
      }
      await prefsNotifier.selectActiveSite(item.site.id);
      if (!mounted) return;
      router?.go(AppRoutes.homeForRole(item.membership.role));
    } else if (item.membership.isPending) {
      await prefsNotifier.selectActiveSite(null);
      if (!mounted) return;
      router?.go(AppRoutes.residentHome);
    }
  }

  Future<void> _toggleDefaultSite(
    SiteMembershipWithSite item,
    bool isCurrentlyDefault,
  ) async {
    final nextId = isCurrentlyDefault ? null : item.site.id;
    await ref.read(userSitePreferencesProvider.notifier).setDefaultSite(nextId);
    if (!mounted) return;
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
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final sitesAsync = ref.watch(mySitesProvider);
    final selectedSiteId = ref.watch(selectedSiteIdProvider);
    final defaultSiteId = ref.watch(effectiveDefaultSiteIdProvider);
    final user = ref.watch(authSessionProvider).asData?.value;
    final canPop =
        (GoRouter.maybeOf(context)?.canPop() ?? false) ||
        Navigator.of(context).canPop();

    return Scaffold(
      appBar: AppBar(
        leading: canPop
            ? BackButton(
                onPressed: () {
                  final router = GoRouter.maybeOf(context);
                  if (router != null && router.canPop()) {
                    router.pop();
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
              )
            : null,
        title: const Text('Pilih Wilayah'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang daftar wilayah',
            onPressed: () => ref.read(mySitesProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: sitesAsync.when(
          loading: () => const LoadingStateView(
            message: 'Memuat daftar wilayah Anda...',
            detail: 'Memeriksa keanggotaan aktif dan pengajuan tertunda.',
          ),
          error: (error, _) => ErrorStateView.fromFailure(
            AppFailure.fromException(error),
            title: 'Gagal memuat wilayah',
            onRetry: () => ref.read(mySitesProvider.notifier).refresh(),
          ),
          data: (sites) {
            final activeSites = sites
                .where((item) => item.membership.isActive)
                .toList(growable: false);
            final hasActiveDefault =
                defaultSiteId != null &&
                activeSites.any((item) => item.site.id == defaultSiteId);
            final showDefaultCheckbox =
                activeSites.length >= 2 && !hasActiveDefault;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(CivicTokens.spaceLg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (user != null) ...[
                        Text(
                          'Masuk sebagai ${user.email}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: CivicTokens.spaceMd),
                      ],
                      if (sites.isNotEmpty) ...[
                        Text('Wilayah Anda', style: textTheme.titleLarge),
                        const SizedBox(height: CivicTokens.spaceXs),
                        Text(
                          'Pilih wilayah yang ingin dibuka sekarang.',
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                        if (showDefaultCheckbox) ...[
                          const SizedBox(height: CivicTokens.spaceSm),
                          Material(
                            color: tokens.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                CivicTokens.radiusControl,
                              ),
                              side: BorderSide(color: tokens.borderHairline),
                            ),
                            child: CheckboxListTile(
                              value: _setTappedAsDefault,
                              onChanged: (value) => setState(
                                () => _setTappedAsDefault = value ?? true,
                              ),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text(
                                'Jadikan sebagai wilayah utama saya',
                              ),
                              subtitle: const Text(
                                'Wilayah yang Anda ketuk akan otomatis dibuka di kunjungan berikutnya.',
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: CivicTokens.spaceMd),
                        for (final item in sites) ...[
                          OnboardingSiteMembershipCard(
                            item: item,
                            isSelected: item.site.id == selectedSiteId,
                            isDefault: item.site.id == defaultSiteId,
                            onTap: () => _handleSiteTap(
                              item,
                              shouldApplyDefault:
                                  showDefaultCheckbox && _setTappedAsDefault,
                            ),
                            onToggleDefault: item.membership.isActive
                                ? () => _toggleDefaultSite(
                                      item,
                                      item.site.id == defaultSiteId,
                                    )
                                : null,
                          ),
                          const SizedBox(height: CivicTokens.spaceMd),
                        ],
                        const SizedBox(height: CivicTokens.spaceSm),
                        OnboardingAddOrJoinCard(
                          onCreateSite: () => _openCreateSite(context),
                          onJoinByCode: () => _openJoinSheet(context),
                        ),
                      ] else ...[
                        OnboardingAddOrJoinCard(
                          onCreateSite: () => _openCreateSite(context),
                          onJoinByCode: () => _openJoinSheet(context),
                        ),
                        const SizedBox(height: CivicTokens.spaceLg),
                        EmptyStateView(
                          title: 'Belum tergabung di wilayah mana pun',
                          description:
                              'Buat wilayah baru untuk mulai menyiapkan titik patroli, atau gabung menggunakan kode undangan.',
                          icon: Icons.location_city_outlined,
                          actionLabel: 'Gabung Pakai Kode Undangan',
                          onAction: () => _openJoinSheet(context),
                        ),
                      ],
                      const SizedBox(height: CivicTokens.spaceSection),
                      OutlinedButton.icon(
                        onPressed: () => ref
                            .read(authActionControllerProvider.notifier)
                            .signOut(),
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Keluar dari Akun'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
