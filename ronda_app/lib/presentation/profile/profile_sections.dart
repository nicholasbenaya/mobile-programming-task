import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/admin/site_members_settings_screen.dart';
import 'package:ronda_app/presentation/auth/create_site_screen.dart';
import 'package:ronda_app/presentation/auth/join_site_sheet.dart';
import 'package:ronda_app/presentation/auth/site_onboarding_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/shared/site_quick_switcher_sheet.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Shared navigation helper pushing a GoRouter path or MaterialPageRoute fallback.
void pushProfileDestination(BuildContext context, String route, Widget fallback) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    router.push(route);
  } else {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => fallback));
  }
}

/// Shared card container for Unified Profil sections.
class ProfileSectionCard extends StatelessWidget {
  const ProfileSectionCard({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        side: BorderSide(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: CivicTokens.spaceMd),
            child,
          ],
        ),
      ),
    );
  }
}

/// Section (b) of Unified Profil tab: Active site, default toggle, switcher & Admin controls.
class ProfileActiveSiteSection extends ConsumerWidget {
  const ProfileActiveSiteSection({super.key, required this.active});

  final SiteMembershipWithSite? active;

  Future<void> _regenerateCode(BuildContext context, WidgetRef ref, Site site) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Buat Kode Undangan Baru?'),
        content: const Text('Kode undangan lama tidak akan bisa digunakan lagi oleh anggota baru.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogCtx).pop(false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(dialogCtx).pop(true), child: const Text('Buat Kode Baru')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final updated = await ref.read(mySitesProvider.notifier).regenerateInviteCode(site.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kode undangan baru: ${updated.inviteCode}')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final membership = active;

    if (membership == null) {
      return ProfileSectionCard(
        title: 'Wilayah Aktif & Wilayah Utama',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge.custom(
                label: 'Belum Gabung Wilayah',
                icon: Icons.explore_outlined,
                tone: StatusTone.offline,
                compact: true,
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            FilledButton.icon(
              onPressed: () => showModalBottomSheet<void>(
                context: context, isScrollControlled: true, useSafeArea: true,
                builder: (_) => const JoinSiteSheet(),
              ),
              icon: const Icon(Icons.vpn_key_outlined, size: 18),
              label: const Text('Gabung Pakai Kode Undangan'),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton.icon(
              onPressed: () => pushProfileDestination(context, AppRoutes.createSite, const CreateSiteScreen()),
              icon: const Icon(Icons.add_location_alt_outlined, size: 18),
              label: const Text('Buat Wilayah Baru'),
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            TextButton.icon(
              onPressed: () => pushProfileDestination(context, AppRoutes.onboarding, const SiteOnboardingScreen()),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Kelola Semua Wilayah'),
            ),
          ],
        ),
      );
    }

    final site = membership.site;
    final role = membership.membership.role;
    final isDefault = ref.watch(effectiveDefaultSiteIdProvider) == site.id;

    return ProfileSectionCard(
      title: 'Wilayah Aktif & Wilayah Utama',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(site.name, style: textTheme.titleMedium),
          const SizedBox(height: CivicTokens.spaceXs),
          Wrap(
            spacing: CivicTokens.spaceSm,
            runSpacing: CivicTokens.spaceXs,
            children: [
              StatusBadge.custom(label: role.labelId, icon: Icons.verified_user_outlined, tone: StatusTone.verified, compact: true),
              StatusBadge.custom(label: site.siteType.labelId, icon: Icons.location_city_outlined, tone: StatusTone.offline, compact: true),
              if (isDefault)
                const StatusBadge.custom(label: 'Wilayah Utama', icon: Icons.star_rounded, tone: StatusTone.priority, compact: true),
            ],
          ),
          const SizedBox(height: CivicTokens.spaceSm),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Jadikan Wilayah Utama'),
            subtitle: const Text('Otomatis masuk ke wilayah ini setiap kali aplikasi dibuka.'),
            value: isDefault,
            onChanged: (value) async {
              await ref.read(userSitePreferencesProvider.notifier).setDefaultSite(value ? site.id : null);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(value ? '${site.name} dijadikan wilayah utama.' : 'Wilayah utama dinonaktifkan.')),
              );
            },
          ),
          OutlinedButton.icon(
            onPressed: () => showSiteQuickSwitcherSheet(context),
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Pindah / Tambah Wilayah'),
          ),
          if (role == SiteRole.admin) ...[
            const SizedBox(height: CivicTokens.spaceMd),
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surfaceNested,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Kode Undangan Wilayah', style: textTheme.labelMedium),
                    const SizedBox(height: CivicTokens.spaceXs),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            site.inviteCode,
                            style: tokens.forensicMono.copyWith(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1.5),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Salin kode undangan',
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: site.inviteCode));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kode undangan ${site.inviteCode} disalin.')));
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Ganti kode undangan',
                          onPressed: () => _regenerateCode(context, ref, site),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            FilledButton.icon(
              onPressed: () => pushProfileDestination(
                context,
                AppRoutes.adminSiteManagement,
                SiteMembersSettingsScreen(activeMembership: membership, showAppBar: true),
              ),
              icon: const Icon(Icons.manage_accounts_outlined, size: 18),
              label: const Text('Kelola Anggota & Pengaturan Wilayah'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Section (c) of Unified Profil tab: Role-aware shortcuts pushing real GoRouter routes.
class ProfileShortcutsSection extends ConsumerWidget {
  const ProfileShortcutsSection({super.key, required this.active});

  final SiteMembershipWithSite active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = active.membership.role;
    final site = active.site;
    final flaggedCount = role == SiteRole.admin
        ? (ref.watch(auditQueueProvider(AuditQueryParams(siteId: site.id, preset: AuditFilterPreset.flaggedReview))).asData?.value.length ?? 0)
        : 0;

    return ProfileSectionCard(
      title: 'Pintasan Layanan & Pengawasan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ShortcutTile(
            icon: Icons.assignment_outlined,
            title: 'Laporan Lingkungan & Titip Rumah',
            subtitle: 'Kelola laporan warga dan pantauan rumah kosong',
            onTap: () => pushProfileDestination(context, AppRoutes.reports, ReportsHubScreen(activeMembership: active, showAppBar: true)),
          ),
          const Divider(height: 1),
          _ShortcutTile(
            icon: Icons.emergency_share_outlined,
            title: 'Riwayat Darurat SOS',
            subtitle: 'Lihat catatan panggilan darurat wilayah',
            onTap: () => pushProfileDestination(
              context,
              AppRoutes.reportsWithTab('sos'),
              ReportsHubScreen(activeMembership: active, initialSection: ReportsSection.sosHistory, showAppBar: true),
            ),
          ),
          if (role == SiteRole.admin) ...[
            const Divider(height: 1),
            _ShortcutTile(
              icon: Icons.fact_check_outlined,
              title: 'Audit Patroli Pos',
              subtitle: 'Tinjau bukti foto, jarak GPS, dan verifikasi manual',
              trailing: flaggedCount > 0
                  ? StatusBadge.custom(label: '$flaggedCount Flag', icon: Icons.warning_amber_rounded, tone: StatusTone.flagged, compact: true)
                  : null,
              onTap: () => pushProfileDestination(context, AppRoutes.adminAudit, AdminAuditListScreen(siteId: site.id, showAppBar: true)),
            ),
            const Divider(height: 1),
            _ShortcutTile(
              icon: Icons.bar_chart_rounded,
              title: 'Rekap & Ekspor Kepatuhan',
              subtitle: 'Grafik ronde bulanan dan ekspor CSV / PDF',
              onTap: () => pushProfileDestination(
                context,
                AppRoutes.adminCompliance,
                ComplianceDashboardScreen(siteId: site.id, siteName: site.name, showAppBar: true),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: tokens.brandPrimary),
      title: Text(title, style: textTheme.titleSmall),
      subtitle: Text(subtitle, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailing != null) ...[trailing!, const SizedBox(width: CivicTokens.spaceXs)],
          Icon(Icons.chevron_right_rounded, color: tokens.inkSecondary),
        ],
      ),
      onTap: onTap,
    );
  }
}
