import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/shift_collision_rules.dart';
import 'package:ronda_app/presentation/shared/controlled_dropdown_field.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Borderless V3 Officer sheet for requesting a peer shift swap (`>= H-3j` enforced).
class ShiftSwapRequestSheet extends ConsumerStatefulWidget {
  const ShiftSwapRequestSheet({
    super.key,
    required this.siteId,
    required this.schedule,
    required this.currentUserId,
    required this.monthSchedules,
    this.existingSwaps = const <ShiftSwap>[],
    this.nowProvider,
  });

  final String siteId;
  final PatrolSchedule schedule;
  final String currentUserId;
  final List<PatrolSchedule> monthSchedules;
  final List<ShiftSwap> existingSwaps;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<ShiftSwapRequestSheet> createState() => _ShiftSwapRequestSheetState();
}

class _ShiftSwapRequestSheetState extends ConsumerState<ShiftSwapRequestSheet> {
  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();
  String? _targetOfficerId;
  String? _targetScheduleId;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(
    String? effectiveTargetOfficerId,
    String? effectiveTargetScheduleId,
  ) async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (effectiveTargetOfficerId == null) {
      setState(() => _errorMessage = 'Pilih rekan petugas pengganti terlebih dahulu.');
      return;
    }

    final targetSchedule = effectiveTargetScheduleId == null
        ? null
        : widget.monthSchedules.cast<PatrolSchedule?>().firstWhere(
            (s) => s?.id == effectiveTargetScheduleId,
            orElse: () => null,
          );
    final validation = ShiftCollisionRules.validateSwapRequest(
      sourceSchedule: widget.schedule,
      requesterId: widget.currentUserId,
      targetOfficerId: effectiveTargetOfficerId,
      now: (widget.nowProvider?.call() ?? DateTime.now()).toUtc(),
      siteSchedules: widget.monthSchedules,
      existingSwaps: widget.existingSwaps,
      targetSchedule: targetSchedule,
    );
    if (!validation.isValid) {
      setState(() => _errorMessage = validation.message ?? 'Pengajuan tukar jaga tidak memenuhi aturan.');
      return;
    }

    var didPop = false;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final created = await ref.read(scheduleActionControllerProvider.notifier).requestShiftSwap(
        siteId: widget.siteId,
        scheduleId: widget.schedule.id,
        targetOfficerId: effectiveTargetOfficerId,
        targetScheduleId: effectiveTargetScheduleId,
        reason: _reasonCtrl.text.trim(),
      );
      if (mounted) {
        didPop = true;
        Navigator.of(context).pop(created);
      }
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted && !didPop) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final members = ref.watch(siteMembersProvider(widget.siteId)).asData?.value ?? const <SiteMemberDetail>[];
    final peers = members
        .where((m) => m.membership.isActive && m.membership.role.isStaff && m.profile.id != widget.currentUserId)
        .toList(growable: false);

    final String? effectiveTargetOfficerId =
        peers.any((p) => p.profile.id == _targetOfficerId)
        ? _targetOfficerId
        : (peers.isNotEmpty ? peers.first.profile.id : null);

    final peerSchedules = effectiveTargetOfficerId == null
        ? const <PatrolSchedule>[]
        : widget.monthSchedules
              .where(
                (s) =>
                    s.officerId == effectiveTargetOfficerId &&
                    s.status == ScheduleStatus.scheduled &&
                    s.id != widget.schedule.id,
              )
              .toList(growable: false);

    final String? effectiveTargetScheduleId =
        peerSchedules.any((s) => s.id == _targetScheduleId)
        ? _targetScheduleId
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        MediaQuery.viewInsetsOf(context).bottom + CivicTokens.spaceSection,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Ajukan Tukar Jaga', style: textTheme.titleLarge),
              const SizedBox(height: CivicTokens.spaceXs),
              Text(
                '${widget.schedule.shiftName} · ${formatIndonesianDate(widget.schedule.shiftDate)} (${formatWibTimeRange(widget.schedule.startsAt, widget.schedule.endsAt)})',
                style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
              ),
              const SizedBox(height: CivicTokens.spaceSm),
              Material(
                color: tokens.statusFlaggedTint,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceSm),
                  child: Text(
                    'Pengajuan tukar jaga wajib dikirim minimal 3 jam sebelum shift dimulai.',
                    style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: CivicTokens.spaceSm),
                Material(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceSm),
                    child: Text(_errorMessage!, style: textTheme.bodySmall?.copyWith(color: tokens.statusEmergencyText)),
                  ),
                ),
              ],
              const SizedBox(height: CivicTokens.spaceMd),
              if (peers.isEmpty)
                Text('Belum ada rekan petugas aktif lain di wilayah ini.', style: textTheme.bodyMedium)
              else ...[
                ControlledDropdownField<String>(
                  value: effectiveTargetOfficerId,
                  enabled: !_isSubmitting,
                  decoration: const InputDecoration(labelText: 'Rekan Pengganti'),
                  items: [
                    for (final peer in peers)
                      DropdownMenuItem<String>(value: peer.profile.id, child: Text(peer.profile.fullName, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() {
                    _targetOfficerId = v;
                    _targetScheduleId = null;
                  }),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                ControlledDropdownField<String?>(
                  value: effectiveTargetScheduleId,
                  enabled: !_isSubmitting,
                  decoration: const InputDecoration(labelText: 'Tukar Dengan Shift Rekan (Opsional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Alihkan 1 Arah (Tanpa Tukar Balik)')),
                    for (final s in peerSchedules)
                      DropdownMenuItem<String?>(
                        value: s.id,
                        child: Text('${s.shiftName} · ${formatIndonesianDate(s.shiftDate)}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _targetScheduleId = v),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                TextFormField(
                  controller: _reasonCtrl,
                  enabled: !_isSubmitting,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Tukar Jaga',
                    hintText: 'Contoh: Ada keperluan keluarga mendesak',
                  ),
                  validator: (v) => (v ?? '').trim().length < 3 ? 'Tuliskan alasan minimal 3 karakter.' : null,
                ),
                const SizedBox(height: CivicTokens.spaceXl),
                FilledButton.icon(
                  onPressed: _isSubmitting ? null : () => _submit(effectiveTargetOfficerId, effectiveTargetScheduleId),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: Text(_isSubmitting ? 'Mengirim...' : 'Kirim Pengajuan Tukar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Borderless V3 section displaying incoming peer swaps and swap history.
class SwapInboxSection extends ConsumerWidget {
  const SwapInboxSection({
    super.key,
    required this.siteId,
    required this.role,
    required this.currentUserId,
    required this.swaps,
  });

  final String siteId;
  final SiteRole role;
  final String currentUserId;
  final List<ShiftSwap> swaps;

  Future<void> _respond(BuildContext context, WidgetRef ref, ShiftSwap swap, {required bool accept}) async {
    try {
      await ref.read(scheduleActionControllerProvider.notifier).respondShiftSwap(siteId: siteId, swapId: swap.id, accept: accept);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(accept ? 'Permintaan tukar jaga diterima dan jadwal diperbarui.' : 'Permintaan tukar jaga ditolak.'),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppFailure.fromException(error).message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.civicTokens;
    final relevant = role == SiteRole.admin
        ? swaps
        : swaps.where((s) => s.targetOfficerId == currentUserId || s.requesterId == currentUserId).toList(growable: false);
    if (relevant.isEmpty) return const SizedBox.shrink();

    final incoming = relevant.where((s) => s.targetOfficerId == currentUserId && s.status == SwapStatus.pending).toList(growable: false);
    final others = relevant.where((s) => !incoming.contains(s)).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (incoming.isNotEmpty) ...[
          Text('Permintaan Tukar Masuk (${incoming.length})', style: textTheme.titleMedium),
          const SizedBox(height: CivicTokens.spaceSm),
          for (final swap in incoming) ...[
            Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Dari ${swap.requesterName ?? 'Petugas Patroli'}', style: textTheme.titleMedium)),
                        StatusBadge.custom(label: swap.status.labelId, icon: swap.status.icon, tone: swap.status.tone, compact: true),
                      ],
                    ),
                    const SizedBox(height: CivicTokens.spaceXs),
                    Text(swap.reason, style: textTheme.bodyMedium),
                    const SizedBox(height: CivicTokens.spaceMd),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _respond(context, ref, swap, accept: false),
                            child: Text('Tolak', style: TextStyle(color: tokens.statusEmergencyText)),
                          ),
                        ),
                        const SizedBox(width: CivicTokens.spaceSm),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _respond(context, ref, swap, accept: true),
                            child: const Text('Terima Tukar Jaga'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
          ],
          const SizedBox(height: CivicTokens.spaceSm),
        ],
        if (others.isNotEmpty) ...[
          Text(role == SiteRole.admin ? 'Riwayat Tukar Jaga Wilayah' : 'Status Pengajuan Tukar Jaga', style: textTheme.titleMedium),
          const SizedBox(height: CivicTokens.spaceSm),
          for (final swap in others) ...[
            Material(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text('${swap.requesterName ?? 'Petugas'} ke ${swap.targetOfficerName ?? 'Rekan'}'),
                subtitle: Text(swap.reason),
                trailing: StatusBadge.custom(label: swap.status.labelId, icon: swap.status.icon, tone: swap.status.tone, compact: true),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
          ],
        ],
      ],
    );
  }
}
