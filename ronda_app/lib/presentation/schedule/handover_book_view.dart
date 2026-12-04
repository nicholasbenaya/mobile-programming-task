import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/presentation/schedule/handover_composer_sheet.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

export 'package:ronda_app/presentation/schedule/handover_composer_sheet.dart'
    show HandoverComposerSheet, HandoverPhotoPicker;

/// Borderless V3 `Buku Mutasi Regu` tab with 15-30m end-of-shift compose guide & pinned confirm CTA.
class HandoverBookView extends ConsumerWidget {
  const HandoverBookView({
    super.key,
    required this.siteId,
    required this.currentUserId,
    this.photoPicker,
    this.nowProvider,
  });

  final String siteId;
  final String currentUserId;
  final HandoverPhotoPicker? photoPicker;
  final DateTime Function()? nowProvider;

  Future<void> _openComposer(BuildContext context, {String? fromScheduleId}) async {
    final created = await showModalBottomSheet<ShiftHandover>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => HandoverComposerSheet(
        siteId: siteId,
        fromScheduleId: fromScheduleId,
        photoPicker: photoPicker,
      ),
    );
    if (created != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catatan Buku Mutasi Regu berhasil disimpan.')),
      );
    }
  }

  Future<void> _acknowledge(BuildContext context, WidgetRef ref, ShiftHandover handover) async {
    try {
      await ref
          .read(scheduleActionControllerProvider.notifier)
          .acknowledgeHandover(siteId: siteId, handoverId: handover.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Serah terima tugas regu berhasil dikonfirmasi.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppFailure.fromException(error).message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final nowUtc = (nowProvider?.call() ?? DateTime.now()).toUtc();
    final monthKey = ScheduleMonthKey(siteId: siteId, year: nowUtc.year, month: nowUtc.month);
    final schedules = ref.watch(siteMonthSchedulesProvider(monthKey)).asData?.value ?? const <PatrolSchedule>[];
    final windowInfo = evaluateHandoverWindowForOfficer(schedules: schedules, officerId: currentUserId, nowUtc: nowUtc);
    final handoversAsync = ref.watch(siteHandoversProvider(siteId));

    return handoversAsync.when(
      loading: () => const LoadingStateView(message: 'Memuat catatan Buku Mutasi Regu...'),
      error: (error, _) => ErrorStateView.fromFailure(
        AppFailure.fromException(error),
        title: 'Gagal memuat Buku Mutasi',
        onRetry: () => ref.invalidate(siteHandoversProvider(siteId)),
      ),
      data: (handovers) {
        if (handovers.isEmpty) {
          return EmptyStateView(
            title: 'Belum ada catatan Buku Mutasi Regu',
            description:
                'Tulis catatan kondisi keamanan, kunci, dan perangkat pos pada 15 - 30 menit akhir shift sebelum pergantian regu.',
            icon: Icons.menu_book_outlined,
            actionLabel: 'Tulis Buku Mutasi',
            onAction: () => _openComposer(context, fromScheduleId: windowInfo.activeShift?.id),
          );
        }

        final latestUnread = handovers
            .where((h) => !h.isAcknowledged)
            .cast<ShiftHandover?>()
            .firstWhere((_) => true, orElse: () => null);

        return ListView(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          children: [
            Material(
              color: windowInfo.isInHandoverComposeWindow ? tokens.statusVerifiedTint : tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 20,
                      color: windowInfo.isInHandoverComposeWindow ? tokens.statusVerified : tokens.accentOperational,
                    ),
                    const SizedBox(width: CivicTokens.spaceSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Buku Mutasi Regu · 15 - 30 Menit Akhir Shift', style: textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(
                            windowInfo.isInHandoverComposeWindow
                                ? 'Shift Anda berakhir dalam ${windowInfo.minutesRemaining} menit. Waktunya menyerahkan catatan ke regu berikutnya.'
                                : 'Catat kondisi lapangan dan inventaris pos menjelang pergantian regu.',
                            style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            if (latestUnread != null) ...[
              _PinnedUnreadHandoverCard(
                handover: latestUnread,
                canAcknowledge: latestUnread.authorId != currentUserId,
                onAcknowledge: () => _acknowledge(context, ref, latestUnread),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
            ],
            Row(
              children: [
                Expanded(child: Text('Riwayat Serah Terima Regu', style: textTheme.titleMedium)),
                FilledButton.icon(
                  onPressed: () => _openComposer(context, fromScheduleId: windowInfo.activeShift?.id),
                  icon: const Icon(Icons.edit_note_outlined, size: 18),
                  label: const Text('Tulis Buku Mutasi'),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            for (final item in handovers) ...[
              Material(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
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
                                Text(item.authorName ?? 'Petugas Patroli', style: textTheme.titleMedium),
                                Text(
                                  formatForensicWibDateTime(item.createdAt),
                                  style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                                ),
                              ],
                            ),
                          ),
                          StatusBadge.custom(
                            label: item.isAcknowledged ? 'Diterima Regu' : 'Menunggu Konfirmasi',
                            icon: item.isAcknowledged ? Icons.check_circle_outline : Icons.mark_chat_unread_outlined,
                            tone: item.isAcknowledged ? StatusTone.verified : StatusTone.flagged,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: CivicTokens.spaceSm),
                      Text(item.summary, style: textTheme.bodyMedium),
                      if (item.assetStatus.trim().isNotEmpty) ...[
                        const SizedBox(height: CivicTokens.spaceSm),
                        Text('Aset & Kunci: ${item.assetStatus}', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                      ],
                      if (item.photoPath != null && item.photoPath!.trim().isNotEmpty) ...[
                        const SizedBox(height: CivicTokens.spaceSm),
                        Row(
                          children: [
                            Icon(Icons.photo_camera_outlined, size: 16, color: tokens.inkSecondary),
                            const SizedBox(width: CivicTokens.spaceXs),
                            Expanded(
                              child: Text('Lampiran foto kondisi pos tersedia', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                            ),
                          ],
                        ),
                      ],
                      if (item.isAcknowledged) ...[
                        const SizedBox(height: CivicTokens.spaceSm),
                        Text(
                          'Dikonfirmasi oleh ${item.acknowledgedByName ?? 'Regu Berikutnya'} pada ${formatForensicWibDateTime(item.acknowledgedAt!)}',
                          style: textTheme.labelSmall?.copyWith(color: tokens.statusVerified),
                        ),
                      ] else if (item.authorId != currentUserId) ...[
                        const SizedBox(height: CivicTokens.spaceMd),
                        OutlinedButton.icon(
                          onPressed: () => _acknowledge(context, ref, item),
                          icon: const Icon(Icons.task_alt_rounded, size: 18),
                          label: const Text('Konfirmasi Terima Tugas Regu'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: CivicTokens.spaceMd),
            ],
          ],
        );
      },
    );
  }
}

class _PinnedUnreadHandoverCard extends StatelessWidget {
  const _PinnedUnreadHandoverCard({
    required this.handover,
    required this.canAcknowledge,
    required this.onAcknowledge,
  });

  final ShiftHandover handover;
  final bool canAcknowledge;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: tokens.statusFlaggedTint,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.campaign_outlined, color: tokens.statusFlagged, size: 20),
                const SizedBox(width: CivicTokens.spaceSm),
                Expanded(
                  child: Text(
                    'Serah Terima Regu Menunggu Konfirmasi',
                    style: textTheme.titleMedium?.copyWith(color: tokens.statusFlagged),
                  ),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text('${handover.authorName ?? 'Regu Sebelumnya'}: ${handover.summary}', style: textTheme.bodyMedium),
            if (canAcknowledge) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              FilledButton.icon(
                onPressed: onAcknowledge,
                icon: const Icon(Icons.task_alt_rounded, size: 18),
                label: const Text('Konfirmasi Terima Tugas Regu'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
