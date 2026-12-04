import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/join_site_sheet.dart';
import 'package:ronda_app/presentation/auth/theme_mode_selector.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

/// Google Play mandatory permanent account deletion confirmation flow calling `deleteMyAccount()`.
Future<void> showDeleteAccountConfirmDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final tokens = context.civicTokens;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Hapus Akun Permanen?'),
      content: const Text(
        'Profil, nomor WhatsApp, dan keanggotaan wilayah Anda akan dihapus secara permanen dan tidak dapat dipulihkan. Catatan arsip patroli yang telah dianonimkan tetap disimpan untuk kebutuhan administrasi wilayah.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: tokens.statusEmergency,
            foregroundColor: tokens.onStatusEmergency,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Ya, Hapus Akun Saya'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) {
    return;
  }

  final ok = await ref
      .read(authActionControllerProvider.notifier)
      .deleteMyAccount();
  if (!context.mounted) {
    return;
  }
  if (ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Akun Anda telah dihapus secara permanen.')),
    );
    context.go(AppRoutes.login);
  } else {
    final error = ref.read(authActionControllerProvider).asError?.error;
    final message = error != null
        ? AppFailure.fromException(error).message
        : 'Gagal menghapus akun. Silakan coba lagi.';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Shared V3 borderless Wilayah, profile, unit address, theme, sign-out, and account deletion panel.
/// Supports both unregistered Base Warga (`active == null`) and active Officers/Residents.
class MemberProfilePanel extends ConsumerStatefulWidget {
  const MemberProfilePanel({
    super.key,
    required this.active,
    required this.allowUnitEdit,
  });

  final SiteMembershipWithSite? active;
  final bool allowUnitEdit;

  @override
  ConsumerState<MemberProfilePanel> createState() => _MemberProfilePanelState();
}

class _MemberProfilePanelState extends ConsumerState<MemberProfilePanel> {
  late final TextEditingController _unitController;
  bool _isSavingUnit = false;

  @override
  void initState() {
    super.initState();
    _unitController = TextEditingController(
      text: widget.active?.membership.unitAddress ?? '',
    );
  }

  @override
  void didUpdateWidget(covariant MemberProfilePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active?.site.id != widget.active?.site.id) {
      _unitController.text = widget.active?.membership.unitAddress ?? '';
    }
  }

  @override
  void dispose() {
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _saveUnitAddress() async {
    final active = widget.active;
    if (active == null) return;
    setState(() => _isSavingUnit = true);
    try {
      await ref
          .read(mySitesProvider.notifier)
          .updateMyUnitAddress(
            siteId: active.site.id,
            unitAddress: _unitController.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alamat unit berhasil diperbarui.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingUnit = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final tokens = context.civicTokens;
    final profileAsync = ref.watch(myProfileProvider);
    final user = ref.watch(authSessionProvider).asData?.value;
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection + bottomInset,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        active != null
                            ? 'Identitas & Wilayah Aktif'
                            : 'Identitas Akun',
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: CivicTokens.spaceSm),
                      Text(
                        profileAsync.asData?.value?.fullName ??
                            user?.email ??
                            'Pengguna RondaDigital',
                        style: textTheme.titleMedium,
                      ),
                      if (user != null)
                        Text(
                          user.email,
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      if (profileAsync.asData?.value != null)
                        Text(
                          'WhatsApp: ${profileAsync.asData!.value!.phoneWhatsapp}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.inkSecondary,
                          ),
                        ),
                      const SizedBox(height: CivicTokens.spaceMd),
                      Wrap(
                        spacing: CivicTokens.spaceSm,
                        runSpacing: CivicTokens.spaceSm,
                        children: [
                          if (active != null) ...[
                            StatusBadge.custom(
                              label: active.membership.role.labelId,
                              icon: Icons.verified_user_outlined,
                              tone: StatusTone.verified,
                              compact: true,
                            ),
                            StatusBadge.custom(
                              label: active.site.name,
                              icon: Icons.location_city_outlined,
                              tone: StatusTone.offline,
                              compact: true,
                            ),
                          ] else
                            const StatusBadge.custom(
                              label: 'Belum Gabung Wilayah',
                              icon: Icons.explore_outlined,
                              tone: StatusTone.offline,
                              compact: true,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (active != null && widget.allowUnitEdit) ...[
                const SizedBox(height: CivicTokens.spaceLg),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Alamat Unit / Rumah',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: CivicTokens.spaceSm),
                        TextField(
                          controller: _unitController,
                          enabled: !_isSavingUnit,
                          decoration: const InputDecoration(
                            labelText: 'Blok / Nomor Rumah',
                            hintText: 'Contoh: Blok C No. 08',
                          ),
                        ),
                        const SizedBox(height: CivicTokens.spaceMd),
                        FilledButton(
                          onPressed: _isSavingUnit ? null : _saveUnitAddress,
                          child: const Text('Simpan Alamat Unit'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (active == null) ...[
                const SizedBox(height: CivicTokens.spaceLg),
                FilledButton.icon(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const JoinSiteSheet(),
                  ),
                  icon: const Icon(Icons.vpn_key_outlined),
                  label: const Text('Gabung Pakai Kode Undangan'),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                OutlinedButton.icon(
                  onPressed: () => context.go(AppRoutes.createSite),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Buat Wilayah Baru'),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceLg),
              const ThemeModeSelectorCard(),
              const SizedBox(height: CivicTokens.spaceLg),
              if (active != null) ...[
                OutlinedButton.icon(
                  onPressed: () => context.go(AppRoutes.onboarding),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Ganti atau Gabung Wilayah'),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
              ],
              OutlinedButton.icon(
                onPressed: () =>
                    ref.read(authActionControllerProvider.notifier).signOut(),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Keluar dari Akun'),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: tokens.statusEmergencyText,
                ),
                onPressed: () => showDeleteAccountConfirmDialog(context, ref),
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Hapus Akun Permanen'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
