import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/home/officer_shift_status_card.dart';
import 'package:ronda_app/presentation/reports/empty_house_checkin_screen.dart';
import 'package:ronda_app/presentation/reports/empty_house_form_sheet.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

enum _StaffWatchFilter { all, pending, active }

/// V3 privacy-scoped Titip Rumah Kosong screen.
/// Residents see only their own watches plus Officer patrol photo history.
/// Admins approve/reject pending requests; Staff perform no-QR live photo check-ins.
class EmptyHouseListView extends ConsumerStatefulWidget {
  const EmptyHouseListView({
    super.key,
    required this.activeMembership,
    this.onOpenOfficerCheckin,
  });

  final SiteMembershipWithSite activeMembership;
  final Future<void> Function(EmptyHouseWatch watch)? onOpenOfficerCheckin;

  @override
  ConsumerState<EmptyHouseListView> createState() => _EmptyHouseListViewState();
}

class _EmptyHouseListViewState extends ConsumerState<EmptyHouseListView> {
  _StaffWatchFilter _staffFilter = _StaffWatchFilter.all;

  String get _siteId => widget.activeMembership.site.id;
  SiteRole get _role => widget.activeMembership.membership.role;
  String get _userId => widget.activeMembership.membership.userId;

  Future<void> _runWatchAction(Future<void> Function() action, String okMsg) async {
    try {
      await action();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okMsg)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppFailure.fromException(error).message)),
        );
      }
    }
  }

  Future<void> _openCreateForm() async {
    final created = await showModalBottomSheet<EmptyHouseWatch>(
      context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => EmptyHouseFormSheet(activeMembership: widget.activeMembership),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pengajuan titip rumah kosong dikirim dan menunggu persetujuan pengurus.')));
    }
  }

  Future<void> _openOfficerCheckin(EmptyHouseWatch watch) async {
    if (_role == SiteRole.officer) {
      final gate = ref.read(officerShiftGateProvider(_siteId));
      if (gate.activeShift == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(officerShiftBlockedMessage(gate))));
        return;
      }
    }
    if (widget.onOpenOfficerCheckin != null) {
      await widget.onOpenOfficerCheckin!(watch);
      return;
    }
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute(builder: (_) => EmptyHouseCheckinScreen(site: widget.activeMembership.site, watch: watch)),
    );
    if (outcome != null && mounted) {
      ref.invalidate(emptyHouseCheckinsProvider(watch.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(outcome.isQueuedOffline ? 'Foto pemeriksaan rumah disimpan ke antrean offline.' : 'Foto pemeriksaan rumah kosong berhasil dikirim.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final watchesAsync = ref.watch(emptyHouseWatchesProvider(_siteId));
    final shiftGate = _role == SiteRole.officer ? ref.watch(officerShiftGateProvider(_siteId)) : const OfficerShiftGateState();
    final canOfficerCheckIn = _role != SiteRole.officer || shiftGate.canCheckIn;
    final shiftLockNotice = _role == SiteRole.officer && !canOfficerCheckIn ? officerShiftBlockedMessage(shiftGate) : null;
    final notifier = ref.read(reportActionControllerProvider.notifier);

    return watchesAsync.when(
      loading: () => const LoadingStateView(message: 'Memuat data pantauan rumah kosong...'),
      error: (error, _) => ErrorStateView.fromFailure(
        AppFailure.fromException(error),
        title: 'Gagal memuat data rumah kosong',
        onRetry: () => ref.invalidate(emptyHouseWatchesProvider(_siteId)),
      ),
      data: (rawWatches) {
        // Defense-in-depth: Residents strictly see only their own watches.
        final roleScoped = _role.isStaff
            ? rawWatches
            : rawWatches.where((w) => w.residentId == _userId).toList(growable: false);
        final pendingCount = roleScoped.where((w) => w.status == EmptyHouseStatus.pendingApproval).length;
        final activeCount = roleScoped.where((w) => w.status == EmptyHouseStatus.active).length;
        final visible = !_role.isStaff
            ? roleScoped
            : switch (_staffFilter) {
                _StaffWatchFilter.pending => roleScoped.where((w) => w.status == EmptyHouseStatus.pendingApproval).toList(growable: false),
                _StaffWatchFilter.active => roleScoped.where((w) => w.status == EmptyHouseStatus.active).toList(growable: false),
                _StaffWatchFilter.all => roleScoped,
              };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceSm, CivicTokens.spaceLg, CivicTokens.spaceSm),
              child: _role.isStaff
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text('Pantauan Rumah Kosong', style: textTheme.titleMedium)),
                            OutlinedButton.icon(onPressed: _openCreateForm, icon: const Icon(Icons.add_home_work_outlined, size: 18), label: const Text('Ajukan Titip Rumah')),
                          ],
                        ),
                        const SizedBox(height: CivicTokens.spaceSm),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(label: const Text('Semua'), selected: _staffFilter == _StaffWatchFilter.all, onSelected: (_) => setState(() => _staffFilter = _StaffWatchFilter.all)),
                              const SizedBox(width: CivicTokens.spaceSm),
                              ChoiceChip(label: Text(pendingCount > 0 ? 'Perlu Persetujuan ($pendingCount)' : 'Perlu Persetujuan'), selected: _staffFilter == _StaffWatchFilter.pending, onSelected: (_) => setState(() => _staffFilter = _StaffWatchFilter.pending)),
                              const SizedBox(width: CivicTokens.spaceSm),
                              ChoiceChip(label: Text(activeCount > 0 ? 'Pantauan Aktif ($activeCount)' : 'Pantauan Aktif'), selected: _staffFilter == _StaffWatchFilter.active, onSelected: (_) => setState(() => _staffFilter = _StaffWatchFilter.active)),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: Text('Titip Rumah Anda', style: textTheme.titleMedium)),
                        FilledButton.icon(onPressed: _openCreateForm, icon: const Icon(Icons.home_work_outlined, size: 18), label: const Text('Ajukan Titip Rumah')),
                      ],
                    ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? EmptyStateView(
                      title: _role.isStaff ? 'Tidak ada rumah kosong dalam pantauan' : 'Belum ada pengajuan Titip Rumah',
                      description: _role.isStaff
                          ? 'Belum ada pengajuan atau pantauan rumah kosong pada filter saat ini.'
                          : 'Titipkan rumah Anda saat bepergian agar petugas jaga memprioritaskan pemeriksaan di sekitar rumah Anda.',
                      icon: Icons.home_work_outlined,
                      actionLabel: 'Ajukan Titip Rumah',
                      onAction: _openCreateForm,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceXs, CivicTokens.spaceLg, CivicTokens.space2xl),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: CivicTokens.spaceMd),
                      itemBuilder: (context, index) {
                        final item = visible[index];
                        return _EmptyHouseCard(
                          item: item,
                          role: _role,
                          currentUserId: _userId,
                          tokens: tokens,
                          onApprove: () => _runWatchAction(
                            () => notifier.reviewEmptyHouseWatch(siteId: _siteId, watchId: item.id, approve: true, note: 'Disetujui pengurus sebagai prioritas patroli sementara.'),
                            'Titip rumah kosong disetujui menjadi Pos Sementara Aktif.',
                          ),
                          onReject: () => _runWatchAction(
                            () => notifier.reviewEmptyHouseWatch(siteId: _siteId, watchId: item.id, approve: false, note: 'Pengajuan ditolak pengurus.'),
                            'Pengajuan titip rumah kosong ditolak.',
                          ),
                          onOfficerCheckin: canOfficerCheckIn ? () => _openOfficerCheckin(item) : null,
                          officerShiftLockNotice: shiftLockNotice,
                          onMarkReturned: () => _runWatchAction(
                            () => notifier.markResidentReturned(siteId: _siteId, watchId: item.id),
                            'Status rumah kosong ditandai sudah kembali ke rumah.',
                          ),
                          onCancel: () => _runWatchAction(
                            () => notifier.cancelEmptyHouseWatch(siteId: _siteId, watchId: item.id),
                            'Pengajuan pantauan rumah dibatalkan.',
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _EmptyHouseCard extends ConsumerWidget {
  const _EmptyHouseCard({
    required this.item, required this.role, required this.currentUserId, required this.tokens,
    required this.onApprove, required this.onReject, required this.onOfficerCheckin,
    required this.onMarkReturned, required this.onCancel, this.officerShiftLockNotice,
  });

  final EmptyHouseWatch item;
  final SiteRole role;
  final String currentUserId;
  final CivicTokens tokens;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback? onOfficerCheckin;
  final VoidCallback onMarkReturned;
  final VoidCallback onCancel;
  final String? officerShiftLockNotice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final isOwn = item.residentId == currentUserId;
    final showHistory = item.status == EmptyHouseStatus.active || item.status == EmptyHouseStatus.returned;
    final checkinsAsync = showHistory ? ref.watch(emptyHouseCheckinsProvider(item.id)) : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceXs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(item.houseLabel, style: textTheme.titleMedium),
                StatusBadge.custom(label: item.status.labelId, icon: item.status.icon, tone: item.status.tone, compact: true),
              ],
            ),
            if (role.isStaff && item.residentName != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(item.residentName!, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
              ),
            const SizedBox(height: CivicTokens.spaceSm),
            ForensicStrip(
              entries: [
                ForensicEntry(label: 'Periode', value: '${formatIndonesianDate(item.startDate)} - ${formatIndonesianDate(item.endDate)}', icon: Icons.date_range_outlined),
                ForensicEntry(label: 'Kontak Darurat', value: item.emergencyContact, icon: Icons.phone_outlined),
              ],
            ),
            if (item.notes.trim().isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              Text(item.notes, style: textTheme.bodyMedium),
            ],
            if (item.reviewNote.trim().isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceXs),
              Text('Catatan pengurus: ${item.reviewNote}', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
            ],
            if (checkinsAsync != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              checkinsAsync.when(
                loading: () => Text('Memuat riwayat pantauan petugas...', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                error: (_, _) => const SizedBox.shrink(),
                data: (checkins) => DecoratedBox(
                  decoration: BoxDecoration(color: tokens.surfaceSubtle, borderRadius: BorderRadius.circular(CivicTokens.radiusControl)),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceMd),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Riwayat Pantauan Petugas (${checkins.length})', style: textTheme.labelLarge),
                        const SizedBox(height: CivicTokens.spaceXs),
                        if (checkins.isEmpty)
                          Text('Belum ada foto pemeriksaan dari petugas jaga.', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary))
                        else
                          for (final entry in checkins.take(3))
                            Padding(
                              padding: const EdgeInsets.only(top: CivicTokens.spaceXs),
                              child: Text(
                                '${entry.officerName ?? 'Petugas Jaga'} · ${formatForensicWibDateTime(entry.capturedAtClient)} (${entry.distanceMeters.toStringAsFixed(0)} m)${entry.officerNote.trim().isNotEmpty ? ': ${entry.officerNote}' : ''}',
                                style: textTheme.bodySmall,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (role == SiteRole.admin && item.status == EmptyHouseStatus.pendingApproval) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Row(
                children: [
                  Expanded(child: FilledButton.icon(onPressed: onApprove, icon: const Icon(Icons.verified_outlined, size: 18), label: const Text('Setujui Pantauan'))),
                  const SizedBox(width: CivicTokens.spaceSm),
                  OutlinedButton(onPressed: onReject, child: Text('Tolak', style: TextStyle(color: tokens.statusEmergencyText))),
                ],
              ),
            ],
            if (role.isStaff && item.status == EmptyHouseStatus.active) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              if (onOfficerCheckin != null)
                FilledButton.icon(onPressed: onOfficerCheckin, icon: const Icon(Icons.photo_camera_outlined, size: 18), label: const Text('Ambil Foto Pemeriksaan Rumah'))
              else if (officerShiftLockNotice != null)
                DecoratedBox(
                  decoration: BoxDecoration(color: tokens.surfaceSubtle, borderRadius: BorderRadius.circular(CivicTokens.radiusControl)),
                  child: Padding(
                    padding: const EdgeInsets.all(CivicTokens.spaceSm),
                    child: Text(officerShiftLockNotice!, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                  ),
                ),
            ],
            if (isOwn && item.status == EmptyHouseStatus.active) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceSm,
                children: [
                  FilledButton.icon(onPressed: onMarkReturned, icon: const Icon(Icons.check_circle_outline, size: 18), label: const Text('Saya Sudah Kembali ke Rumah')),
                  OutlinedButton(onPressed: onCancel, child: Text('Batalkan', style: TextStyle(color: tokens.statusEmergencyText))),
                ],
              ),
            ] else if (isOwn && item.status == EmptyHouseStatus.pendingApproval) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              OutlinedButton(onPressed: onCancel, child: Text('Batalkan Pengajuan', style: TextStyle(color: tokens.statusEmergencyText))),
            ],
          ],
        ),
      ),
    );
  }
}
