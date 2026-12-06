import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/admin/site_operational_settings_sheet.dart';
import 'package:ronda_app/presentation/auth/site_member_card.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Concise Admin Wilayah screen for Invite Code, Member Approvals, and Operational Settings sheet.
class SiteMembersSettingsScreen extends ConsumerStatefulWidget {
  const SiteMembersSettingsScreen({
    super.key,
    required this.activeMembership,
    this.showAppBar = false,
  });

  final SiteMembershipWithSite activeMembership;
  final bool showAppBar;

  @override
  ConsumerState<SiteMembersSettingsScreen> createState() =>
      _SiteMembersSettingsScreenState();
}

class _SiteMembersSettingsScreenState
    extends ConsumerState<SiteMembersSettingsScreen> {
  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openOperationalSettings(
    SiteMembershipWithSite currentMembership,
  ) async {
    final saved = await showSiteOperationalSettingsSheet(
      context,
      activeMembership: currentMembership,
    );
    if (saved == true && mounted) {
      _showSnack('Pengaturan wilayah berhasil disimpan.');
    }
  }

  Future<void> _regenerateInviteCode(Site site) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buat Kode Undangan Baru?'),
        content: const Text(
          'Kode undangan lama tidak akan bisa digunakan lagi oleh anggota baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Buat Kode Baru'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final updated = await ref
          .read(mySitesProvider.notifier)
          .regenerateInviteCode(site.id);
      _showSnack('Kode undangan baru: ${updated.inviteCode}');
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    }
  }

  Future<void> _updateMember(
    SiteMemberDetail detail, {
    SiteRole? role,
    MembershipStatus? status,
  }) async {
    final ok = await ref
        .read(authActionControllerProvider.notifier)
        .updateMember(
          membershipId: detail.membership.id,
          role: role,
          status: status,
        );
    if (!mounted) return;
    if (ok) {
      _showSnack('Data anggota ${detail.profile.fullName} diperbarui.');
    } else {
      final error = ref.read(authActionControllerProvider).asError?.error;
      _showSnack(
        error != null
            ? AppFailure.fromException(error).message
            : 'Gagal memperbarui anggota.',
      );
    }
  }

  Future<void> _removeMember(SiteMemberDetail detail) async {
    final ok = await ref
        .read(authActionControllerProvider.notifier)
        .removeMember(detail.membership.id);
    if (!mounted) return;
    if (ok) {
      _showSnack('Anggota ${detail.profile.fullName} dihapus dari wilayah.');
    } else {
      final error = ref.read(authActionControllerProvider).asError?.error;
      _showSnack(
        error != null
            ? AppFailure.fromException(error).message
            : 'Gagal menghapus anggota.',
      );
    }
  }

  String _formatHour(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  @override
  Widget build(BuildContext context) {
    final liveMembership = ref.watch(activeMembershipProvider);
    final currentMembership =
        liveMembership?.site.id == widget.activeMembership.site.id
            ? liveMembership!
            : widget.activeMembership;
    final site = currentMembership.site;
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final currentUserId = ref.watch(authSessionProvider).asData?.value?.id;
    final membersAsync = ref.watch(siteMembersProvider(site.id));
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection + bottomInset,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SiteInviteCodeCard(
                inviteCode: site.inviteCode,
                onCopy: () async {
                  await Clipboard.setData(ClipboardData(text: site.inviteCode));
                  _showSnack('Kode undangan ${site.inviteCode} disalin.');
                },
                onRegenerate: () => _regenerateInviteCode(site),
              ),
              const SizedBox(height: CivicTokens.spaceLg),
              DecoratedBox(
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
                      Text(
                        'Pengaturan Operasional Wilayah',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: CivicTokens.spaceXs),
                      Text(
                        '${site.name} · ${site.siteType.labelId}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: CivicTokens.spaceSm),
                      Wrap(
                        spacing: CivicTokens.spaceSm,
                        runSpacing: CivicTokens.spaceSm,
                        children: [
                          StatusBadge.custom(
                            label: 'Geofence ${site.defaultGeofenceMeters} m',
                            icon: Icons.radar_rounded,
                            tone: StatusTone.offline,
                            compact: true,
                          ),
                          StatusBadge.custom(
                            label: 'SLA SOS ${site.sosEscalationMinutes} mnt',
                            icon: Icons.timer_outlined,
                            tone: StatusTone.offline,
                            compact: true,
                          ),
                          StatusBadge.custom(
                            label:
                                'Ronde ${site.normalRoundMinutes}/${site.peakRoundMinutes} mnt (${_formatHour(site.peakNightStartHour)}-${_formatHour(site.peakNightEndHour)})',
                            icon: Icons.nightlight_outlined,
                            tone: StatusTone.offline,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: CivicTokens.spaceMd),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _openOperationalSettings(currentMembership),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Ubah Pengaturan Operasional'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceSection),
              Text('Persetujuan & Anggota Wilayah', style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceMd),
              membersAsync.when(
                loading: () => const LoadingStateView(
                  message: 'Memuat daftar anggota wilayah...',
                ),
                error: (error, _) => ErrorStateView.fromFailure(
                  AppFailure.fromException(error),
                  onRetry: () => ref.invalidate(siteMembersProvider(site.id)),
                ),
                data: (members) {
                  if (members.isEmpty) {
                    return const EmptyStateView(
                      title: 'Belum ada anggota lain',
                      description:
                          'Bagikan kode undangan wilayah agar petugas patroli dan warga dapat bergabung.',
                      icon: Icons.group_add_outlined,
                    );
                  }
                  return Column(
                    children: [
                      for (final detail in members) ...[
                        SiteMemberManagementCard(
                          detail: detail,
                          isSelf: detail.membership.userId == currentUserId,
                          onApprove: (approvedRole) => _updateMember(
                            detail,
                            role: approvedRole,
                            status: MembershipStatus.active,
                          ),
                          onReject: () => _removeMember(detail),
                          onChangeRole: (role) =>
                              _updateMember(detail, role: role),
                          onToggleSuspend: () => _updateMember(
                            detail,
                            status:
                                detail.membership.status ==
                                        MembershipStatus.suspended
                                    ? MembershipStatus.active
                                    : MembershipStatus.suspended,
                          ),
                        ),
                        const SizedBox(height: CivicTokens.spaceMd),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );

    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Anggota & Pengaturan Wilayah')),
      body: SafeArea(child: body),
    );
  }
}
