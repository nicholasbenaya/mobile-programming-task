import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/member_profile_panel.dart';
import 'package:ronda_app/presentation/auth/theme_mode_selector.dart';
import 'package:ronda_app/presentation/profile/profile_sections.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Unified 4-section `Profil` tab rendered on dock index 3 for ALL roles (and 0-site Base Warga).
class UnifiedProfileTab extends ConsumerStatefulWidget {
  const UnifiedProfileTab({super.key, required this.activeMembership});

  final SiteMembershipWithSite? activeMembership;

  @override
  ConsumerState<UnifiedProfileTab> createState() => _UnifiedProfileTabState();
}

class _UnifiedProfileTabState extends ConsumerState<UnifiedProfileTab> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _unitController;
  bool _hydratedProfile = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _phoneController = TextEditingController();
    _unitController = TextEditingController(
      text: widget.activeMembership?.membership.unitAddress ?? '',
    );
  }

  @override
  void didUpdateWidget(covariant UnifiedProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeMembership?.site.id !=
        widget.activeMembership?.site.id) {
      _unitController.text = widget.activeMembership?.membership.unitAddress ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  void _syncProfileFields(UserProfile? profile) {
    if (profile == null || _hydratedProfile) return;
    _hydratedProfile = true;
    _nameController.text = profile.fullName;
    _phoneController.text = profile.phoneWhatsapp;
  }

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      final ok = await ref
          .read(authActionControllerProvider.notifier)
          .updateMyProfile(
            fullName: _nameController.text.trim(),
            phoneWhatsapp: _phoneController.text.trim(),
          );
      if (!ok) {
        final err = ref.read(authActionControllerProvider).asError?.error;
        if (err != null) throw err;
      }

      final active = widget.activeMembership;
      if (active != null) {
        await ref
            .read(mySitesProvider.notifier)
            .updateMyUnitAddress(
              siteId: active.site.id,
              unitAddress: _unitController.text.trim(),
            );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil pribadi berhasil disimpan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildAppearanceAndAccount(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final pushService = ref.watch(pushNotificationServiceProvider);
    final hasToken = pushService.cachedDeviceFcmToken?.isNotEmpty ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ThemeModeSelectorCard(),
        const SizedBox(height: CivicTokens.spaceLg),
        ProfileSectionCard(
          title: 'Diagnostik Notifikasi Darurat',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceXs,
                children: [
                  StatusBadge.custom(
                    label: pushService.isInitialized ? 'Alarm Lokal Aktif' : 'Siaga Realtime',
                    icon: Icons.notifications_active_outlined,
                    tone: pushService.isInitialized ? StatusTone.verified : StatusTone.offline,
                    compact: true,
                  ),
                  StatusBadge.custom(
                    label: hasToken ? 'Push FCM Terhubung' : 'Mode Realtime Lokal',
                    icon: Icons.cloud_done_outlined,
                    tone: hasToken ? StatusTone.verified : StatusTone.offline,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Text(
                'Saluran Alarm Android: ${Env.sosNotificationChannelId}',
                style: tokens.forensicMono.copyWith(color: tokens.inkSecondary),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              OutlinedButton.icon(
                onPressed: () async {
                  await pushService.syncTokenForCurrentUser(ref.read(sosRepositoryProvider));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Status notifikasi darurat telah diperbarui.')),
                  );
                },
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Sinkronkan Notifikasi'),
              ),
            ],
          ),
        ),
        const SizedBox(height: CivicTokens.spaceLg),
        OutlinedButton.icon(
          onPressed: () => ref.read(authActionControllerProvider.notifier).signOut(),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Keluar dari Akun'),
        ),
        const SizedBox(height: CivicTokens.spaceSm),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: tokens.statusEmergencyText),
          onPressed: () => showDeleteAccountConfirmDialog(context, ref),
          icon: const Icon(Icons.delete_forever_outlined),
          label: Text(
            'Hapus Akun Permanen',
            style: textTheme.labelLarge?.copyWith(color: tokens.statusEmergencyText),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final profile = ref.watch(myProfileProvider).asData?.value;
    final user = ref.watch(authSessionProvider).asData?.value;
    _syncProfileFields(profile);

    final active = widget.activeMembership;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.space2xl + CivicTokens.spaceSection + bottomInset,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProfileSectionCard(
                title: 'Profil Pribadi',
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (user != null) ...[
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: tokens.surfaceSubtle,
                              child: Icon(Icons.person_rounded, size: 20, color: tokens.brandPrimary),
                            ),
                            const SizedBox(width: CivicTokens.spaceSm),
                            Expanded(
                              child: Text(
                                user.email,
                                style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: CivicTokens.spaceMd),
                      ],
                      TextFormField(
                        controller: _nameController,
                        enabled: !_isSaving,
                        decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                        validator: (v) => (v ?? '').trim().length < 2 ? 'Nama lengkap minimal 2 karakter.' : null,
                      ),
                      const SizedBox(height: CivicTokens.spaceSm),
                      TextFormField(
                        controller: _phoneController,
                        enabled: !_isSaving,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Nomor WhatsApp', hintText: 'Contoh: 081234567890'),
                      ),
                      if (active != null) ...[
                        const SizedBox(height: CivicTokens.spaceSm),
                        TextFormField(
                          controller: _unitController,
                          enabled: !_isSaving,
                          decoration: const InputDecoration(labelText: 'Blok / Nomor Rumah', hintText: 'Contoh: Blok C No. 08'),
                        ),
                      ],
                      const SizedBox(height: CivicTokens.spaceMd),
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _saveProfile,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Simpan Profil'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceLg),
              ProfileActiveSiteSection(active: active),
              if (active != null) ...[
                const SizedBox(height: CivicTokens.spaceLg),
                ProfileShortcutsSection(active: active),
              ],
              const SizedBox(height: CivicTokens.spaceLg),
              _buildAppearanceAndAccount(context),
            ],
          ),
        ),
      ),
    );
  }
}
