import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/shared/v3_bento_metric_tile.dart';
import 'package:ronda_app/presentation/shared/v3_round_bar_chart.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';

/// Compact shortcut descriptor shown near the top of `SharedTimelineHomeScreen`.
@immutable
class V3QuickPillAction {
  const V3QuickPillAction({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

Widget _cardBox(CivicTokens t, {required Widget child, Color? color, EdgeInsetsGeometry? pad, VoidCallback? onTap}) {
  final inner = Padding(padding: pad ?? const EdgeInsets.all(CivicTokens.spaceLg), child: child);
  return Material(
    color: color ?? t.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CivicTokens.radiusCard), side: BorderSide(color: t.borderHairline)),
    clipBehavior: Clip.antiAlias,
    child: onTap != null ? InkWell(onTap: onTap, child: inner) : inner,
  );
}

/// Proportional rounded-control shortcut strip (`radiusControl = 12 dp`) for 1-tap actions.
class V3QuickActionPillRow extends StatelessWidget {
  const V3QuickActionPillRow({super.key, required this.actions});
  final List<V3QuickPillAction> actions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(CivicTokens.radiusControl);
    return Wrap(
      spacing: CivicTokens.spaceSm, runSpacing: CivicTokens.spaceSm,
      children: [
        for (final a in actions)
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: tokens.borderHairline)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: a.onTap, borderRadius: radius,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: CivicTokens.minCompactTapTarget),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceMd, vertical: 9),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(a.icon, size: 16, color: tokens.inkPrimary), const SizedBox(width: 6), Text(a.label, style: textTheme.labelSmall?.copyWith(color: tokens.inkPrimary, fontWeight: FontWeight.w700))]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Resident entry tiles, tappable aggregate round timeline, and tappable recent reports.
/// Strictly NEVER exposes individual checkpoint scan times or unverified checkpoint gaps.
class ResidentAggregateTimelineSection extends StatelessWidget {
  const ResidentAggregateTimelineSection({
    super.key, required this.rounds, required this.ownEmptyHouse, required this.reports,
    required this.onOpenReports, required this.onOpenEmptyHouse, required this.onOpenCreateReport, required this.onTapRound,
  });

  final List<PatrolRoundEvaluation> rounds;
  final EmptyHouseWatch? ownEmptyHouse;
  final List<IncidentReport> reports;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenEmptyHouse;
  final VoidCallback onOpenCreateReport;
  final VoidCallback onTapRound;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final houseVal = switch (ownEmptyHouse?.status) {
      EmptyHouseStatus.active => 'Dipantau',
      EmptyHouseStatus.pendingApproval => 'Menunggu',
      _ => 'Ajukan',
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: V3BentoMetricTile(value: '${reports.length}', label: 'Laporan Lingkungan', subtitle: 'Pantau & lapor sekitar', leadingIcon: Icons.assignment_outlined, onTap: onOpenReports)),
        const SizedBox(width: CivicTokens.spaceMd),
        Expanded(child: V3BentoMetricTile(value: houseVal, label: 'Titip Rumah / Mudik', subtitle: ownEmptyHouse?.houseLabel ?? 'Prioritas cek saat mudik', leadingIcon: Icons.home_work_outlined, onTap: onOpenEmptyHouse)),
      ]),
      const SizedBox(height: CivicTokens.spaceXl),
      Text('Lini Masa Ronde Wilayah', style: textTheme.titleLarge),
      const SizedBox(height: CivicTokens.spaceSm),
      for (final eval in rounds.reversed.take(3)) ...[_AggregateRoundCard(evaluation: eval, onTap: onTapRound), const SizedBox(height: CivicTokens.spaceSm)],
      const SizedBox(height: CivicTokens.spaceLg),
      Row(children: [
        Expanded(child: Text('Laporan Lingkungan Terbaru', style: textTheme.titleLarge)),
        TextButton.icon(onPressed: onOpenCreateReport, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('+ Buat Laporan')),
      ]),
      if (reports.isEmpty)
        _cardBox(tokens, onTap: onOpenCreateReport, child: Text('Belum ada laporan warga terbaru. Ketuk untuk melaporkan gangguan fasilitas atau lingkungan.', style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary)))
      else
        for (final r in reports.take(3)) ...[
          _cardBox(
            tokens, onTap: onOpenReports,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(r.category.icon, size: 20, color: tokens.brandPrimary),
              const SizedBox(width: CivicTokens.spaceMd),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.title, style: textTheme.titleMedium),
                Text('Dilaporkan oleh ${r.isAnonymous ? 'Warga (Anonim)' : ((r.reporterName?.trim().isNotEmpty ?? false) ? r.reporterName!.trim() : 'Warga Wilayah')}', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
              ])),
              const SizedBox(width: CivicTokens.spaceSm),
              StatusBadge.custom(label: r.status.labelId, icon: r.status.icon, tone: r.status.tone, compact: true),
            ]),
          ),
          const SizedBox(height: CivicTokens.spaceSm),
        ],
    ]);
  }
}

/// Prominent 2-column Officer entry tiles shown regardless of active shift state.
class OfficerHomeActionTiles extends StatelessWidget {
  const OfficerHomeActionTiles({
    super.key, required this.openReportsCount, required this.activeEmptyHouseCount,
    required this.unreadHandoverCount, required this.onOpenReports, required this.onOpenHandover,
  });

  final int openReportsCount;
  final int activeEmptyHouseCount;
  final int unreadHandoverCount;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenHandover;

  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: V3BentoMetricTile(value: '${openReportsCount + activeEmptyHouseCount}', label: 'Laporan & Titip Rumah', subtitle: '$openReportsCount laporan · $activeEmptyHouseCount rumah', leadingIcon: Icons.assignment_outlined, onTap: onOpenReports)),
    const SizedBox(width: CivicTokens.spaceMd),
    Expanded(child: V3BentoMetricTile(value: '$unreadHandoverCount', label: 'Buku Mutasi', subtitle: unreadHandoverCount > 0 ? '$unreadHandoverCount catatan belum dibaca' : 'Serah terima regu jaga', leadingIcon: Icons.menu_book_outlined, onTap: onOpenHandover)),
  ]);
}

/// Officer offline queue banner, expanded collective round checklist, and quick report action.
class OfficerChecklistTimelineSection extends StatelessWidget {
  const OfficerChecklistTimelineSection({
    super.key, required this.currentRound, required this.checkpoints, required this.activeEmptyHouses,
    required this.pendingOfflineCount, required this.onOpenOfflineQueue, required this.onScanCheckpoint,
    required this.onOpenEmptyHouse, required this.onOpenCreateReport, this.currentUserId,
  });

  final PatrolRoundEvaluation currentRound;
  final List<Checkpoint> checkpoints;
  final List<EmptyHouseWatch> activeEmptyHouses;
  final int pendingOfflineCount;
  final VoidCallback onOpenOfflineQueue;
  final ValueChanged<Checkpoint> onScanCheckpoint;
  final VoidCallback onOpenEmptyHouse;
  final VoidCallback onOpenCreateReport;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (pendingOfflineCount > 0) ...[
        _cardBox(
          tokens, color: tokens.statusFlaggedTint, pad: const EdgeInsets.all(CivicTokens.spaceMd), onTap: onOpenOfflineQueue,
          child: Row(children: [
            Icon(Icons.cloud_off_outlined, size: 18, color: tokens.statusFlagged),
            const SizedBox(width: CivicTokens.spaceSm),
            Expanded(child: Text('$pendingOfflineCount check-in tersimpan tanpa sinyal. Ketuk untuk lihat antrean.', style: textTheme.bodySmall?.copyWith(color: tokens.statusFlagged, fontWeight: FontWeight.w600))),
            Icon(Icons.chevron_right_rounded, color: tokens.statusFlagged),
          ]),
        ),
        const SizedBox(height: CivicTokens.spaceMd),
      ],
      Row(children: [
        Expanded(child: Text('Daftar Pos Ronde ${currentRound.window.displayRangeLabel}', style: textTheme.titleLarge)),
        TextButton.icon(onPressed: onOpenCreateReport, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('+ Buat Laporan')),
      ]),
      const SizedBox(height: CivicTokens.spaceSm),
      if (checkpoints.isEmpty)
        _cardBox(tokens, child: Text('Belum ada pos patroli aktif. Hubungi pengurus wilayah untuk menambahkan pos.', style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary)))
      else
        for (final cp in checkpoints) ...[
          _cardBox(
            tokens, pad: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceMd),
            child: Row(children: [
              Icon(
                currentRound.verifiedCheckpointIds.contains(cp.id) ? Icons.check_circle_rounded : (currentRound.flaggedCheckpointIds.contains(cp.id) ? Icons.warning_amber_rounded : Icons.radio_button_unchecked_rounded),
                size: 20,
                color: currentRound.verifiedCheckpointIds.contains(cp.id) ? tokens.statusVerified : (currentRound.flaggedCheckpointIds.contains(cp.id) ? tokens.statusFlagged : tokens.inkSecondary),
              ),
              const SizedBox(width: CivicTokens.spaceMd),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(cp.name, style: textTheme.titleMedium), Text(cp.code, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary))])),
              if (currentRound.verifiedCheckpointIds.contains(cp.id))
                StatusBadge.custom(
                  label: collectiveCheckpointStatusLabel(CheckpointVisualStatus.verified, role: SiteRole.officer, verifiedInCurrentRound: true, verifiedByCurrentUser: currentRound.isCheckpointVerifiedBy(cp.id, currentUserId)),
                  icon: Icons.check_circle_outline, tone: StatusTone.verified, compact: true,
                )
              else
                TextButton(onPressed: () => onScanCheckpoint(cp), child: const Text('Pindai')),
            ]),
          ),
          const SizedBox(height: CivicTokens.spaceSm),
        ],
      for (final w in activeEmptyHouses.take(3)) ...[
        _cardBox(
          tokens, pad: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceSm),
          child: ListTile(
            leading: Icon(Icons.home_work_outlined, color: tokens.brandPrimary), title: Text(w.houseLabel), subtitle: const Text('Prioritas cek foto tanpa QR'),
            trailing: StatusBadge.custom(
              label: currentRound.verifiedEmptyHouseIds.contains(w.id) ? collectiveCheckpointStatusLabel(CheckpointVisualStatus.verified, role: SiteRole.officer, verifiedInCurrentRound: true, verifiedByCurrentUser: currentRound.isEmptyHouseVerifiedBy(w.id, currentUserId)) : 'Prioritas',
              icon: currentRound.verifiedEmptyHouseIds.contains(w.id) ? Icons.check_circle_outline : Icons.camera_alt_outlined,
              tone: currentRound.verifiedEmptyHouseIds.contains(w.id) ? StatusTone.verified : StatusTone.flagged, compact: true,
            ),
            onTap: onOpenEmptyHouse,
          ),
        ),
        const SizedBox(height: CivicTokens.spaceSm),
      ],
    ]);
  }
}

/// Admin entry cards, fast-approval banner, flagged audit preview, bar chart, and tappable round timeline.
class AdminAuditTimelineSection extends StatelessWidget {
  const AdminAuditTimelineSection({
    super.key, required this.flaggedCheckins, required this.rounds, required this.openReportsCount,
    required this.activeOrPendingWatchCount, required this.pendingMembersCount, required this.pendingEmptyHouses,
    required this.onOpenAudit, required this.onOpenReports, required this.onOpenEmptyHouse, required this.onOpenCompliance,
    required this.onOpenSiteManagement, required this.onOpenCheckinDetail, required this.onReviewEmptyHouse,
  });

  final List<PatrolCheckin> flaggedCheckins;
  final List<PatrolRoundEvaluation> rounds;
  final int openReportsCount;
  final int activeOrPendingWatchCount;
  final int pendingMembersCount;
  final List<EmptyHouseWatch> pendingEmptyHouses;
  final VoidCallback onOpenAudit;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenEmptyHouse;
  final VoidCallback onOpenCompliance;
  final VoidCallback onOpenSiteManagement;
  final ValueChanged<PatrolCheckin> onOpenCheckinDetail;
  final void Function(EmptyHouseWatch watch, bool approve) onReviewEmptyHouse;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final buckets = rounds.map((e) => V3RoundBarBucket(label: e.window.shortLabel, complianceRatio: e.completionRate ?? 0.0, isActive: e.status == PatrolRoundStatus.inProgress, isPeakNight: e.window.isPeakNight)).toList(growable: false);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: V3BentoMetricTile(value: '${flaggedCheckins.length}', label: 'Antrean Audit Pos', subtitle: flaggedCheckins.isNotEmpty ? 'Perlu tinjauan segera' : 'Semua pos tertib', leadingIcon: Icons.fact_check_outlined, onTap: onOpenAudit)),
        const SizedBox(width: CivicTokens.spaceMd),
        Expanded(child: V3BentoMetricTile(value: '${openReportsCount + activeOrPendingWatchCount}', label: 'Laporan & Titip Rumah', subtitle: '$openReportsCount laporan · $activeOrPendingWatchCount rumah', leadingIcon: Icons.assignment_outlined, onTap: onOpenReports)),
      ]),
      const SizedBox(height: CivicTokens.spaceMd),
      _cardBox(
        tokens, pad: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceMd), onTap: onOpenCompliance,
        child: Row(children: [
          Icon(Icons.bar_chart_rounded, size: 22, color: tokens.brandPrimary),
          const SizedBox(width: CivicTokens.spaceMd),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Kepatuhan & Ekspor', style: textTheme.titleMedium),
            Text('Rekap kepatuhan ronde dan ekspor CSV atau PDF', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
          ])),
          Icon(Icons.chevron_right_rounded, color: tokens.inkSecondary),
        ]),
      ),
      const SizedBox(height: CivicTokens.spaceLg),
      if (pendingMembersCount > 0 || pendingEmptyHouses.isNotEmpty) ...[
        _cardBox(
          tokens, color: tokens.statusFlaggedTint,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Menunggu Persetujuan', style: textTheme.titleMedium?.copyWith(color: tokens.statusFlagged)),
            if (pendingMembersCount > 0) Row(children: [Expanded(child: Text('$pendingMembersCount permohonan anggota baru')), TextButton(onPressed: onOpenSiteManagement, child: const Text('Kelola'))]),
            for (final w in pendingEmptyHouses.take(2))
              Row(children: [Expanded(child: InkWell(onTap: onOpenEmptyHouse, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('Titip Rumah: ${w.houseLabel}')))), TextButton(onPressed: () => onReviewEmptyHouse(w, false), child: const Text('Tolak')), FilledButton(onPressed: () => onReviewEmptyHouse(w, true), child: const Text('Setujui'))]),
          ]),
        ),
        const SizedBox(height: CivicTokens.spaceLg),
      ],
      if (flaggedCheckins.isNotEmpty) ...[
        Text('Tinjauan Audit Terbaru', style: textTheme.titleLarge),
        const SizedBox(height: CivicTokens.spaceSm),
        for (final item in flaggedCheckins.take(3)) ...[
          _cardBox(
            tokens, onTap: () => onOpenCheckinDetail(item),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.officerName ?? 'Petugas Patroli', style: textTheme.titleMedium), Text(item.targetDisplayLabel, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary))])),
              const StatusBadge.custom(label: 'Perlu Tinjauan', icon: Icons.warning_amber_rounded, tone: StatusTone.flagged, compact: true),
            ]),
          ),
          const SizedBox(height: CivicTokens.spaceSm),
        ],
        const SizedBox(height: CivicTokens.spaceMd),
      ],
      V3RoundBarChart(buckets: buckets, title: 'Kepatuhan per Ronde', subtitle: '2j Normal · 1j Rawan'),
      const SizedBox(height: CivicTokens.spaceLg),
      Text('Lini Masa Ronde Wilayah', style: textTheme.titleLarge),
      const SizedBox(height: CivicTokens.spaceSm),
      for (final eval in rounds.reversed.take(4)) ...[_AggregateRoundCard(evaluation: eval, onTap: onOpenAudit), const SizedBox(height: CivicTokens.spaceSm)],
    ]);
  }
}

class _AggregateRoundCard extends StatelessWidget {
  const _AggregateRoundCard({required this.evaluation, required this.onTap});
  final PatrolRoundEvaluation evaluation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final (label, icon, tone, summary) = switch (evaluation.status) {
      PatrolRoundStatus.completed => ('Aman', Icons.check_circle_outline, StatusTone.verified, evaluation.totalTargetCount == 0 ? 'Ronde tercatat selesai tanpa kendala.' : '${evaluation.verifiedTargetCount}/${evaluation.totalTargetCount} titik terpantau aman.'),
      PatrolRoundStatus.inProgress => ('Berlangsung', Icons.timelapse_rounded, StatusTone.flagged, 'Regu patroli sedang bertugas pada jadwal ronde ini.'),
      PatrolRoundStatus.missed => ('Belum Lengkap', Icons.warning_amber_rounded, StatusTone.rejected, '${evaluation.verifiedTargetCount}/${evaluation.totalTargetCount} titik tercatat selesai pada ronde ini.'),
      PatrolRoundStatus.upcoming => ('Mendatang', Icons.schedule_outlined, StatusTone.offline, 'Ronde patroli terjadwal berikutnya.'),
    };
    return _cardBox(
      tokens, onTap: onTap,
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Ronde ${evaluation.window.displayRangeLabel}', style: textTheme.titleMedium), Text(summary, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary))])),
        const SizedBox(width: CivicTokens.spaceSm),
        StatusBadge.custom(label: label, icon: icon, tone: tone, compact: true),
      ]),
    );
  }
}
