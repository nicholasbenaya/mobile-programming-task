import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Officer sheet showing locally queued offline check-ins and manual retry sync control.
class OfflineQueueSheet extends ConsumerStatefulWidget {
  const OfflineQueueSheet({super.key, required this.siteId});

  final String siteId;

  @override
  ConsumerState<OfflineQueueSheet> createState() => _OfflineQueueSheetState();
}

class _OfflineQueueSheetState extends ConsumerState<OfflineQueueSheet> {
  bool _isSyncing = false;
  String? _syncFeedback;
  bool _isFeedbackError = false;

  Future<void> _runManualSync() async {
    setState(() {
      _isSyncing = true;
      _syncFeedback = null;
      _isFeedbackError = false;
    });

    try {
      final summary = await ref
          .read(checkinActionControllerProvider.notifier)
          .syncNow(widget.siteId);
      if (!mounted) {
        return;
      }
      setState(() {
        _syncFeedback =
            'Sinkronisasi selesai: ${summary.syncedCount} berhasil, ${summary.remainingCount} tersisa.';
        _isFeedbackError = summary.failedCount > 0;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _syncFeedback = AppFailure.fromException(error).message;
        _isFeedbackError = true;
      });
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  StatusBadge _badgeForItem(OfflineQueueItem item) {
    return switch (item.syncState) {
      OfflineSyncState.failed => StatusBadge.custom(
        label: item.syncState.labelId,
        icon: Icons.sync_problem_outlined,
        tone: StatusTone.rejected,
        compact: true,
      ),
      OfflineSyncState.uploadingPhoto ||
      OfflineSyncState.submitting => StatusBadge.custom(
        label: item.syncState.labelId,
        icon: Icons.cloud_upload_outlined,
        tone: StatusTone.flagged,
        compact: true,
      ),
      OfflineSyncState.synced => StatusBadge.custom(
        label: item.syncState.labelId,
        icon: Icons.cloud_done_outlined,
        tone: StatusTone.verified,
        compact: true,
      ),
      OfflineSyncState.pending => const StatusBadge(
        status: OperationalStatus.offlinePending,
        compact: true,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final itemsAsync = ref.watch(pendingOfflineItemsProvider(widget.siteId));

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Antrean Sinkronisasi Offline',
                    style: textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup antrean offline',
                  onPressed: _isSyncing
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Check-in yang diambil saat jaringan tidak tersedia tersimpan aman di perangkat dan akan diunggah otomatis saat kembali online.',
              style: textTheme.bodyMedium,
            ),
            if (_syncFeedback != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: _isFeedbackError
                      ? tokens.statusEmergencyTint
                      : tokens.statusVerifiedTint,
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Text(
                    _syncFeedback!,
                    style: textTheme.bodyMedium?.copyWith(
                      color: _isFeedbackError
                          ? tokens.statusEmergencyText
                          : tokens.statusVerified,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            Flexible(
              child: itemsAsync.when(
                loading: () => const LoadingStateView(
                  message: 'Memuat antrean sinkronisasi lokal...',
                ),
                error: (error, _) => ErrorStateView.fromFailure(
                  AppFailure.fromException(error),
                  onRetry: () => ref.invalidate(
                    pendingOfflineItemsProvider(widget.siteId),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return const EmptyStateView(
                      title: 'Semua check-in tersinkronisasi',
                      description:
                          'Tidak ada bukti patroli yang menunggu unggahan di perangkat ini.',
                      icon: Icons.cloud_done_outlined,
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: CivicTokens.spaceSm),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(CivicTokens.spaceMd),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.checkpointName ?? item.checkpointId,
                                      style: textTheme.titleMedium,
                                    ),
                                  ),
                                  const SizedBox(width: CivicTokens.spaceSm),
                                  _badgeForItem(item),
                                ],
                              ),
                              const SizedBox(height: CivicTokens.spaceSm),
                              ForensicStrip(
                                entries: [
                                  ForensicEntry(
                                    label: 'Waktu Foto',
                                    value: formatForensicWibTime(
                                      item.capturedAtClient,
                                    ),
                                    icon: Icons.schedule_outlined,
                                  ),
                                  ForensicEntry(
                                    label: 'SHA-256',
                                    value: ForensicStrip.formatHashPreview(
                                      item.photoSha256,
                                    ),
                                    icon: Icons.fingerprint_outlined,
                                  ),
                                  ForensicEntry(
                                    label: 'Percobaan',
                                    value: '${item.retryCount}x',
                                    icon: Icons.refresh_rounded,
                                  ),
                                ],
                              ),
                              if (item.lastError != null &&
                                  item.lastError!.trim().isNotEmpty) ...[
                                const SizedBox(height: CivicTokens.spaceSm),
                                Text(
                                  item.lastError!,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: tokens.statusEmergencyText,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: CivicTokens.spaceLg),
            FilledButton.icon(
              onPressed: _isSyncing ? null : _runManualSync,
              icon: _isSyncing
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: tokens.onBrandPrimary,
                      ),
                    )
                  : const Icon(Icons.sync_rounded),
              label: Text(
                _isSyncing ? 'Menyinkronkan...' : 'Sinkronkan Sekarang',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Persistent Officer header pill showing queued offline check-ins and opening [OfflineQueueSheet].
class OfficerPendingSyncBar extends StatelessWidget {
  const OfficerPendingSyncBar({
    super.key,
    required this.pendingCount,
    required this.onTap,
  });

  final int pendingCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    return Material(
      color: tokens.statusFlaggedTint,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: tokens.statusFlagged.withValues(alpha: 0.4),
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: CivicTokens.spaceLg,
            vertical: CivicTokens.spaceSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: StatusBadge(
                  status: OperationalStatus.offlinePending,
                  labelOverride: '$pendingCount Menunggu Sinkronisasi',
                  compact: true,
                ),
              ),
              const SizedBox(width: CivicTokens.spaceSm),
              Text(
                'Buka Antrean',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.statusFlagged,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: tokens.statusFlagged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
