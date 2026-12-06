import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/presentation/shared/evidence_photo_viewer.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

enum _SosHistoryFilter { all, active, resolved, falseAlarm }

extension _SosHistoryFilterMeta on _SosHistoryFilter {
  String get labelId => switch (this) {
    _SosHistoryFilter.all => 'Semua',
    _SosHistoryFilter.active => 'Aktif',
    _SosHistoryFilter.resolved => 'Selesai',
    _SosHistoryFilter.falseAlarm => 'Alarm Palsu',
  };

  bool matches(SosEvent sos) => switch (this) {
    _SosHistoryFilter.all => true,
    _SosHistoryFilter.active => sos.isActive,
    _SosHistoryFilter.resolved => sos.status == SosStatus.resolved,
    _SosHistoryFilter.falseAlarm => sos.status == SosStatus.cancelledFalseAlarm,
  };
}

/// Filterable SOS history list showing chronology, notes, and resolution evidence photos.
class SosHistoryListView extends ConsumerStatefulWidget {
  const SosHistoryListView({super.key, required this.siteId});

  final String siteId;

  @override
  ConsumerState<SosHistoryListView> createState() => _SosHistoryListViewState();
}

class _SosHistoryListViewState extends ConsumerState<SosHistoryListView> {
  _SosHistoryFilter _filter = _SosHistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(sosHistoryProvider(widget.siteId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            CivicTokens.spaceLg,
            CivicTokens.spaceSm,
            CivicTokens.spaceLg,
            CivicTokens.spaceXs,
          ),
          child: Row(
            children: [
              for (final filter in _SosHistoryFilter.values) ...[
                ChoiceChip(
                  label: Text(filter.labelId),
                  selected: _filter == filter,
                  onSelected: (_) => setState(() => _filter = filter),
                ),
                const SizedBox(width: CivicTokens.spaceSm),
              ],
            ],
          ),
        ),
        Expanded(
          child: historyAsync.when(
            loading: () => const LoadingStateView(
              message: 'Memuat riwayat panggilan darurat SOS...',
            ),
            error: (error, _) => ErrorStateView.fromFailure(
              AppFailure.fromException(error),
              title: 'Gagal memuat riwayat SOS',
              onRetry: () => ref.invalidate(sosHistoryProvider(widget.siteId)),
            ),
            data: (items) {
              final filtered = items.where(_filter.matches).toList(growable: false);
              if (filtered.isEmpty) {
                return EmptyStateView(
                  title: _filter == _SosHistoryFilter.all
                      ? 'Belum ada riwayat darurat SOS'
                      : 'Tidak ada SOS dengan status ${_filter.labelId}',
                  description: _filter == _SosHistoryFilter.all
                      ? 'Seluruh panggilan darurat dan dokumentasi penanganannya di wilayah ini akan tercatat di sini.'
                      : 'Pilih filter status lain atau tampilkan semua catatan panggilan darurat wilayah.',
                  icon: Icons.emergency_outlined,
                  actionLabel: _filter != _SosHistoryFilter.all ? 'Tampilkan Semua' : null,
                  onAction: _filter != _SosHistoryFilter.all
                      ? () => setState(() => _filter = _SosHistoryFilter.all)
                      : null,
                );
              }
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(sosHistoryProvider(widget.siteId));
                  await ref.read(sosHistoryProvider(widget.siteId).future);
                },
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    CivicTokens.spaceLg,
                    CivicTokens.spaceSm,
                    CivicTokens.spaceLg,
                    CivicTokens.space2xl,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: CivicTokens.spaceMd),
                  itemBuilder: (context, index) => _SosHistoryCard(sos: filtered[index]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SosHistoryCard extends ConsumerWidget {
  const _SosHistoryCard({required this.sos});

  final SosEvent sos;

  void _openTracker(BuildContext context) {
    if (GoRouter.maybeOf(context) != null) {
      context.push(AppRoutes.sosDetail(sos.id));
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => SosDetailTrackerScreen(sosId: sos.id)),
      );
    }
  }

  String _formatDuration(Duration duration) {
    if (duration.isNegative || duration.inSeconds == 0) return '< 1 dtk';
    final hours = duration.inHours;
    final mins = duration.inMinutes % 60;
    final secs = duration.inSeconds % 60;
    if (hours > 0) return '$hours jam $mins mnt';
    if (mins > 0) return '$mins mnt $secs dtk';
    return '$secs dtk';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isMassal = sos.tier == SosTier.massal || sos.isBroadcastToResidents;
    final photoPath = sos.resolutionPhotoPath?.trim();
    final hasPhoto = photoPath != null && photoPath.isNotEmpty;
    final resolutionNote = sos.resolutionNote?.trim();
    final cancelReason = sos.cancelReason?.trim();
    final responderName = sos.responderName?.trim();

    final chronologyEntries = <ForensicEntry>[
      ForensicEntry(label: 'Dipicu', value: formatForensicWibDateTime(sos.triggeredAt)),
      if (sos.acknowledgedAt != null)
        ForensicEntry(label: 'Direspons', value: formatForensicWibDateTime(sos.acknowledgedAt!)),
      if (sos.onSceneAt != null)
        ForensicEntry(label: 'Tiba di Lokasi', value: formatForensicWibDateTime(sos.onSceneAt!)),
      if (sos.resolvedAt != null)
        ForensicEntry(label: 'Diselesaikan', value: formatForensicWibDateTime(sos.resolvedAt!)),
      if (sos.responseDuration != null)
        ForensicEntry(label: 'Durasi Respons', value: _formatDuration(sos.responseDuration!)),
      if (sos.resolvedAt != null)
        ForensicEntry(
          label: 'Durasi Penanganan',
          value: _formatDuration(sos.resolvedAt!.difference(sos.triggeredAt)),
        ),
    ];

    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _openTracker(context),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: sos.isActive ? tokens.statusEmergencyTint : tokens.surfaceSubtle,
                          borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(CivicTokens.spaceSm),
                          child: Icon(
                            sos.category.icon,
                            size: 20,
                            color: sos.isActive ? tokens.statusEmergencyText : tokens.inkPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: CivicTokens.spaceSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(sos.category.labelId, style: textTheme.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              'Pelapor: ${sos.reporterName ?? 'Warga Wilayah'}',
                              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: tokens.inkSecondary, size: 20),
                    ],
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  Wrap(
                    spacing: CivicTokens.spaceXs,
                    runSpacing: CivicTokens.spaceXs,
                    children: [
                      StatusBadge.custom(
                        label: isMassal ? 'Darurat Massal' : 'Darurat Regu',
                        icon: isMassal ? Icons.campaign_outlined : Icons.shield_outlined,
                        tone: isMassal ? StatusTone.rejected : StatusTone.flagged,
                        compact: true,
                      ),
                      StatusBadge.custom(
                        label: sos.status.labelId,
                        icon: sos.status.icon,
                        tone: sos.status.tone,
                        compact: true,
                      ),
                    ],
                  ),
                  if (sos.addressNote.trim().isNotEmpty) ...[
                    const SizedBox(height: CivicTokens.spaceSm),
                    Text(
                      'Lokasi: ${sos.addressNote.trim()}',
                      style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                    ),
                  ],
                  if (responderName != null && responderName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Petugas: $responderName',
                      style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                    ),
                  ],
                  if (sos.note.trim().isNotEmpty) ...[
                    const SizedBox(height: CivicTokens.spaceXs),
                    Text(sos.note.trim(), style: textTheme.bodyMedium),
                  ],
                  const SizedBox(height: CivicTokens.spaceSm),
                  ForensicStrip(
                    title: 'Kronologi Penanganan (WIB)',
                    layout: ForensicStripLayout.table,
                    entries: chronologyEntries,
                  ),
                  if (resolutionNote != null && resolutionNote.isNotEmpty) ...[
                    const SizedBox(height: CivicTokens.spaceSm),
                    _NoteBanner(label: 'Catatan Penanganan', value: resolutionNote),
                  ] else if (cancelReason != null && cancelReason.isNotEmpty) ...[
                    const SizedBox(height: CivicTokens.spaceSm),
                    _NoteBanner(label: 'Alasan Pembatalan', value: cancelReason),
                  ],
                ],
              ),
            ),
          ),
          if (hasPhoto)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                CivicTokens.spaceMd,
                0,
                CivicTokens.spaceMd,
                CivicTokens.spaceMd,
              ),
              child: EvidencePhotoPreview(
                signedUrlAsync: ref.watch(sosEvidenceSignedUrlProvider(photoPath)),
                title: 'Foto Penyelesaian SOS: ${sos.category.labelId}',
                caption: resolutionNote,
                onRetry: () => ref.invalidate(sosEvidenceSignedUrlProvider(photoPath)),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoteBanner extends StatelessWidget {
  const _NoteBanner({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceSubtle,
        borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: textTheme.labelSmall?.copyWith(color: tokens.inkSecondary)),
            const SizedBox(height: 2),
            Text(value, style: textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
