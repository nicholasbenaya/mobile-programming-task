import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/reports/empty_house_form_sheet.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Privacy-scoped Lapor Rumah Kosong / Mudik screen.
/// Residents strictly see only their own watches; Staff see site watches for patrol priority.
class EmptyHouseListView extends ConsumerStatefulWidget {
  const EmptyHouseListView({super.key, required this.activeMembership});

  final SiteMembershipWithSite activeMembership;

  @override
  ConsumerState<EmptyHouseListView> createState() => _EmptyHouseListViewState();
}

class _EmptyHouseListViewState extends ConsumerState<EmptyHouseListView> {
  bool _activeOnly = true;

  String get _siteId => widget.activeMembership.site.id;
  SiteRole get _role => widget.activeMembership.membership.role;
  String get _userId => widget.activeMembership.membership.userId;

  Future<void> _openCreateForm() async {
    final created = await showModalBottomSheet<EmptyHouseWatch>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          EmptyHouseFormSheet(activeMembership: widget.activeMembership),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lapor rumah kosong berhasil dikirim ke petugas jaga.'),
        ),
      );
    }
  }

  Future<void> _markReturned(EmptyHouseWatch watch) async {
    try {
      await ref
          .read(reportActionControllerProvider.notifier)
          .markResidentReturned(siteId: _siteId, watchId: watch.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Status rumah kosong ditandai sudah kembali.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    }
  }

  Future<void> _cancelWatch(EmptyHouseWatch watch) async {
    try {
      await ref
          .read(reportActionControllerProvider.notifier)
          .cancelEmptyHouseWatch(siteId: _siteId, watchId: watch.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengajuan pantauan rumah dibatalkan.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppFailure.fromException(error).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final watchesAsync = ref.watch(emptyHouseWatchesProvider(_siteId));

    return watchesAsync.when(
      loading: () => const LoadingStateView(
        message: 'Memuat data pantauan rumah kosong...',
      ),
      error: (error, _) => ErrorStateView.fromFailure(
        AppFailure.fromException(error),
        title: 'Gagal memuat data rumah kosong',
        onRetry: () => ref.invalidate(emptyHouseWatchesProvider(_siteId)),
      ),
      data: (rawWatches) {
        // Defense-in-depth: Residents strictly see only their own watches.
        final roleScoped = _role.isStaff
            ? rawWatches
            : rawWatches
                  .where((w) => w.residentId == _userId)
                  .toList(growable: false);

        final visible = (_role.isStaff && _activeOnly)
            ? roleScoped
                  .where((w) => w.status == EmptyHouseStatus.active)
                  .toList(growable: false)
            : roleScoped;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surface,
                border: Border(bottom: BorderSide(color: tokens.borderHairline)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CivicTokens.spaceLg,
                  vertical: CivicTokens.spaceSm,
                ),
                child: Row(
                  children: [
                    if (_role.isStaff) ...[
                      ChoiceChip(
                        label: const Text('Aktif'),
                        selected: _activeOnly,
                        onSelected: (_) => setState(() => _activeOnly = true),
                      ),
                      const SizedBox(width: CivicTokens.spaceSm),
                      ChoiceChip(
                        label: const Text('Semua'),
                        selected: !_activeOnly,
                        onSelected: (_) => setState(() => _activeOnly = false),
                      ),
                      const Spacer(),
                    ] else ...[
                      Expanded(
                        child: Text(
                          'Pantauan Rumah Anda',
                          style: textTheme.titleMedium,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _openCreateForm,
                        icon: const Icon(Icons.home_work_outlined, size: 18),
                        label: const Text('Ajukan Lapor Mudik'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? EmptyStateView(
                      title: _role.isStaff
                          ? 'Tidak ada rumah kosong dalam pantauan'
                          : 'Belum ada pengajuan Lapor Mudik',
                      description: _role.isStaff
                          ? 'Belum ada warga yang menitipkan pantauan rumah kosong pada filter saat ini.'
                          : 'Titipkan rumah Anda saat bepergian agar petugas jaga memprioritaskan patroli di sekitar rumah Anda.',
                      icon: Icons.home_work_outlined,
                      actionLabel: _role.isStaff ? null : 'Ajukan Lapor Mudik',
                      onAction: _role.isStaff ? null : _openCreateForm,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(CivicTokens.spaceLg),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: CivicTokens.spaceMd),
                      itemBuilder: (context, index) {
                        final item = visible[index];
                        final isOwnActive =
                            item.residentId == _userId &&
                            item.status == EmptyHouseStatus.active;
                        return Card(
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.houseLabel,
                                            style: textTheme.titleMedium,
                                          ),
                                          if (_role.isStaff &&
                                              item.residentName != null)
                                            Text(
                                              item.residentName!,
                                              style: textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: tokens.inkSecondary,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: CivicTokens.spaceSm),
                                    StatusBadge.custom(
                                      label: item.status.labelId,
                                      icon: item.status.icon,
                                      tone: item.status.tone,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: CivicTokens.spaceSm),
                                ForensicStrip(
                                  entries: [
                                    ForensicEntry(
                                      label: 'Periode',
                                      value:
                                          '${formatIndonesianDate(item.startDate)} - ${formatIndonesianDate(item.endDate)}',
                                      icon: Icons.date_range_outlined,
                                    ),
                                    ForensicEntry(
                                      label: 'Kontak Darurat',
                                      value: item.emergencyContact,
                                      icon: Icons.phone_outlined,
                                    ),
                                  ],
                                ),
                                if (item.notes.trim().isNotEmpty) ...[
                                  const SizedBox(height: CivicTokens.spaceSm),
                                  Text(item.notes, style: textTheme.bodyMedium),
                                ],
                                if (isOwnActive) ...[
                                  const SizedBox(height: CivicTokens.spaceMd),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () => _markReturned(item),
                                          icon: const Icon(
                                            Icons.check_circle_outline,
                                            size: 18,
                                          ),
                                          label: const Text('Sudah Kembali'),
                                        ),
                                      ),
                                      const SizedBox(width: CivicTokens.spaceSm),
                                      OutlinedButton(
                                        onPressed: () => _cancelWatch(item),
                                        child: Text(
                                          'Batalkan',
                                          style: TextStyle(
                                            color: tokens.statusEmergencyText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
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
