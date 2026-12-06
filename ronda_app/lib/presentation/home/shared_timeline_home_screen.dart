import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/checkin/offline_queue_sheet.dart';
import 'package:ronda_app/presentation/checkin/qr_scan_screen.dart';
import 'package:ronda_app/presentation/home/officer_shift_status_card.dart';
import 'package:ronda_app/presentation/home/timeline_role_sections.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/presentation/reports/empty_house_form_sheet.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/schedule/schedule_hub_screen.dart';
import 'package:ronda_app/presentation/shared/v3_ambient_hero_card.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

enum _HomeSubView { timeline, adminAudit, adminCompliance, reports, residentMapSchedule }

enum _ResidentMapScheduleTab { map, schedule }

final _homeShiftCheckinsProvider = StreamProvider.family<List<PatrolCheckin>, String>((ref, siteId) {
  final since = DateTime.now().toUtc().subtract(const Duration(hours: 18));
  return ref.watch(checkinRepositoryProvider).watchShiftCheckins(siteId: siteId, since: since);
});

/// Unified V3.1 Shared Role Timeline Home adapting progressively for Resident, Officer, and Admin.
class SharedTimelineHomeScreen extends ConsumerStatefulWidget {
  const SharedTimelineHomeScreen({super.key, required this.activeMembership, this.onSelectShellTab, this.nowProvider});

  final SiteMembershipWithSite activeMembership;
  final ValueChanged<int>? onSelectShellTab;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<SharedTimelineHomeScreen> createState() => _SharedTimelineHomeScreenState();
}

class _SharedTimelineHomeScreenState extends ConsumerState<SharedTimelineHomeScreen> {
  _HomeSubView _subView = _HomeSubView.timeline;
  _ResidentMapScheduleTab _residentTab = _ResidentMapScheduleTab.map;
  SosCategory _sosCategory = SosCategory.darurat;
  bool _isTriggeringSos = false;

  Site get _site => widget.activeMembership.site;
  SiteRole get _role => widget.activeMembership.membership.role;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_warmUpGps()));
  }

  Future<void> _warmUpGps() async {
    if (!mounted) return;
    final service = ref.read(locationServiceProvider);
    final notifier = ref.read(lastKnownLocationProvider.notifier);
    try {
      final reading = await service.warmUpIfPermitted();
      if (mounted && reading != null) notifier.update(reading);
    } catch (_) {}
  }

  void _openSosTracker(String sosId) {
    unawaited(ref.read(pushNotificationServiceProvider).stopNativeSosSiren());
    context.go(AppRoutes.sosDetail(sosId));
  }

  void _showSnack(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openSheet(Widget child) => showModalBottomSheet<void>(
    context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => child,
  );

  Future<void> _launchScan(List<Checkpoint> checkpoints, [Checkpoint? expected]) async {
    PatrolSchedule? activeSchedule;
    if (_role == SiteRole.officer) {
      final gate = ref.read(officerShiftGateProvider(_site.id));
      activeSchedule = gate.activeShift;
      if (activeSchedule == null) { _showSnack(officerShiftBlockedMessage(gate)); return; }
    }
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute<CheckinSubmitOutcome>(builder: (_) => QrScanScreen(site: _site, checkpoints: checkpoints, expectedCheckpoint: expected, activeSchedule: activeSchedule)),
    );
    if (!mounted || outcome == null) return;
    _showSnack(outcome.isQueuedOffline ? 'Check-in tersimpan di antrean tanpa sinyal. Akan dikirim otomatis saat terhubung.' : 'Check-in pos berhasil dikirim dan tercatat.');
  }

  Future<void> _triggerResidentSos() async {
    setState(() => _isTriggeringSos = true);
    try {
      final resolved = await resolveReliableSosCoordinates(ref, fallbackLatitude: _site.centerLat, fallbackLongitude: _site.centerLng);
      if (!mounted) return;
      final addressNote = LocationService.formatSosAddressNoteWithGpsStatus(
        baseAddressNote: widget.activeMembership.membership.unitAddress, usedFallbackWithoutGps: resolved.usedFallbackWithoutGps,
      );
      final created = await ref.read(sosActionControllerProvider.notifier).triggerSos(
        siteId: _site.id, category: _sosCategory, latitude: resolved.latitude, longitude: resolved.longitude, addressNote: addressNote,
      );
      if (mounted) context.go(AppRoutes.sosDetail(created.id));
    } catch (error) { _showSnack(AppFailure.fromException(error).message); } finally { if (mounted) setState(() => _isTriggeringSos = false); }
  }

  Future<void> _reviewEmptyHouse(EmptyHouseWatch watch, bool approve) async {
    try {
      await ref.read(reportRepositoryProvider).reviewEmptyHouseWatch(watchId: watch.id, approve: approve);
      ref.invalidate(emptyHouseWatchesProvider(_site.id));
      _showSnack(approve ? 'Titip rumah ${watch.houseLabel} disetujui.' : 'Titip rumah ${watch.houseLabel} ditolak.');
    } catch (error) { _showSnack(AppFailure.fromException(error).message); }
  }

  @override
  Widget build(BuildContext context) {
    if (_subView != _HomeSubView.timeline) return _buildSubView(context);

    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final nowUtc = (widget.nowProvider?.call() ?? ref.watch(scheduleClockProvider)()).toUtc();
    final roundConfig = PatrolRoundConfig.fromSite(_site);
    final currentWindow = PatrolRoundEngine.resolveWindowForTimestamp(timestamp: nowUtc, config: roundConfig);
    final shiftGate = _role == SiteRole.officer ? ref.watch(officerShiftGateProvider(_site.id)) : const OfficerShiftGateState();

    final profile = ref.watch(myProfileProvider).asData?.value;
    final user = ref.watch(authSessionProvider).asData?.value;
    final displayName = (profile?.fullName.trim().isNotEmpty ?? false) ? profile!.fullName.trim() : (user?.email.split('@').first ?? _role.labelId);

    final checkpoints = ref.watch(siteCheckpointsProvider((siteId: _site.id, activeOnly: true))).asData?.value ?? const <Checkpoint>[];
    final activeSos = ref.watch(activeSosEventsProvider(_site.id)).asData?.value ?? const <SosEvent>[];
    final watches = ref.watch(emptyHouseWatchesProvider(_site.id)).asData?.value ?? const <EmptyHouseWatch>[];
    final reports = ref.watch(incidentReportsProvider(ReportQueryKey(siteId: _site.id))).asData?.value ?? const <IncidentReport>[];

    final checkins = _role.isStaff ? (ref.watch(_homeShiftCheckinsProvider(_site.id)).asData?.value ?? const <PatrolCheckin>[]) : const <PatrolCheckin>[];
    final flaggedCheckins = _role == SiteRole.admin
        ? (ref.watch(auditQueueProvider(AuditQueryParams(siteId: _site.id, preset: AuditFilterPreset.flaggedReview))).asData?.value ?? const <PatrolCheckin>[])
        : const <PatrolCheckin>[];

    final rounds = PatrolRoundEngine.evaluateRange(
      startUtc: currentWindow.startUtc.subtract(const Duration(hours: 8)), endUtcExclusive: currentWindow.endUtc,
      checkpoints: checkpoints, emptyHouseWatches: _role.isStaff ? watches : const <EmptyHouseWatch>[], checkins: checkins, nowUtc: nowUtc, config: roundConfig,
    );
    final currentRound = rounds.isNotEmpty
        ? rounds.last
        : PatrolRoundEngine.evaluateWindow(window: currentWindow, checkpoints: checkpoints, checkins: checkins, nowUtc: nowUtc);
    final heroMood = activeSos.isNotEmpty
        ? V3HeroMood.activeSosCrimson
        : (currentWindow.isPeakNight ? V3HeroMood.peakNightIndigoAmber : V3HeroMood.daytimeSky);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceMd, CivicTokens.spaceLg, CivicTokens.spaceSection),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Halo, $displayName', style: textTheme.headlineMedium),
        Text('${_site.name} · ${currentWindow.isPeakNight ? 'Jam Rawan (1 Jam)' : 'Ronde Normal (2 Jam)'}', style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
        const SizedBox(height: CivicTokens.spaceMd),
        V3QuickActionPillRow(actions: _quickActions(activeSos)),
        const SizedBox(height: CivicTokens.spaceLg),
        _buildRoleHero(mood: heroMood, currentRound: currentRound, rounds: rounds, checkpoints: checkpoints, activeSos: activeSos, flaggedCount: flaggedCheckins.length, shiftGate: shiftGate),
        const SizedBox(height: CivicTokens.spaceLg),
          if (_role == SiteRole.admin)
            AdminAuditTimelineSection(
              flaggedCheckins: flaggedCheckins, rounds: rounds,
              pendingMembersCount: ref.watch(siteMembersProvider(_site.id)).asData?.value.where((m) => m.membership.isPending).length ?? 0,
              pendingEmptyHouses: watches.where((w) => w.status == EmptyHouseStatus.pendingApproval).toList(growable: false),
              onOpenCheckinDetail: (item) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AdminAuditDetailScreen(siteId: _site.id, checkin: item))),
              onOpenWilayahTab: () => widget.onSelectShellTab?.call(3), onReviewEmptyHouse: _reviewEmptyHouse,
            )
          else if (_role == SiteRole.officer && shiftGate.canCheckIn)
            OfficerChecklistTimelineSection(
              currentRound: currentRound, checkpoints: checkpoints,
              activeEmptyHouses: watches.where((w) => w.status == EmptyHouseStatus.active).toList(growable: false),
              pendingOfflineCount: ref.watch(pendingOfflineCountProvider(_site.id)).asData?.value ?? 0,
              unreadHandoverCount: ref.watch(siteHandoversProvider(_site.id)).asData?.value.where((h) => !h.isAcknowledged).length ?? 0,
              currentUserId: widget.activeMembership.membership.userId,
              onOpenOfflineQueue: () => _openSheet(OfflineQueueSheet(siteId: _site.id)),
              onScanCheckpoint: (cp) => _launchScan(checkpoints, cp),
              onOpenReports: () => setState(() => _subView = _HomeSubView.reports), onOpenSchedule: () => widget.onSelectShellTab?.call(2),
            )
          else if (_role == SiteRole.officer)
            OfficerOffDutyStatusCard(
              shiftGate: shiftGate, pendingOfflineCount: ref.watch(pendingOfflineCountProvider(_site.id)).asData?.value ?? 0,
              onOpenOfflineQueue: () => _openSheet(OfflineQueueSheet(siteId: _site.id)), onOpenSchedule: () => widget.onSelectShellTab?.call(2),
            )
          else ...[
            Material(
              color: tokens.surface, borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceLg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Bantuan Darurat Wilayah', textAlign: TextAlign.center, style: textTheme.titleLarge),
                  const SizedBox(height: CivicTokens.spaceXs),
                  Text('Tahan tombol merah selama 3 detik untuk membunyikan alarm di perangkat regu jaga.', textAlign: TextAlign.center, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                  const SizedBox(height: CivicTokens.spaceMd),
                  SosHoldButton(onActivated: _triggerResidentSos, isSubmitting: _isTriggeringSos, selectedCategory: _sosCategory, onCategoryChanged: (c) => setState(() => _sosCategory = c)),
                ]),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceLg),
            ResidentAggregateTimelineSection(
              rounds: rounds, ownEmptyHouse: _findOwnEmptyHouse(watches), reports: reports,
              onOpenEmptyHouseForm: () => _openSheet(EmptyHouseFormSheet(activeMembership: widget.activeMembership)),
              onOpenCreateReport: () => _openSheet(IncidentReportFormSheet(site: _site)),
            ),
          ],
      ]),
    );
  }

  EmptyHouseWatch? _findOwnEmptyHouse(List<EmptyHouseWatch> watches) {
    final userId = widget.activeMembership.membership.userId;
    for (final w in watches) {
      if (w.residentId == userId && (w.status == EmptyHouseStatus.active || w.status == EmptyHouseStatus.pendingApproval)) return w;
    }
    return null;
  }

  List<V3QuickPillAction> _quickActions(List<SosEvent> activeSos) => switch (_role) {
    SiteRole.admin => <V3QuickPillAction>[
      V3QuickPillAction(label: 'Antrean Audit', icon: Icons.fact_check_outlined, onTap: () => setState(() => _subView = _HomeSubView.adminAudit)),
      V3QuickPillAction(label: 'Peta Pos', icon: Icons.map_outlined, onTap: () => widget.onSelectShellTab?.call(1)),
      V3QuickPillAction(label: 'Kepatuhan', icon: Icons.bar_chart_rounded, onTap: () => setState(() => _subView = _HomeSubView.adminCompliance)),
      V3QuickPillAction(label: 'Laporan', icon: Icons.assignment_outlined, onTap: () => setState(() => _subView = _HomeSubView.reports)),
    ],
    SiteRole.officer => <V3QuickPillAction>[
      V3QuickPillAction(label: 'Darurat SOS', icon: Icons.emergency_share_outlined, onTap: () => activeSos.isNotEmpty ? _openSosTracker(activeSos.first.id) : widget.onSelectShellTab?.call(3)),
      V3QuickPillAction(label: 'Peta Pos', icon: Icons.map_outlined, onTap: () => widget.onSelectShellTab?.call(1)),
      V3QuickPillAction(label: 'Laporan', icon: Icons.assignment_outlined, onTap: () => setState(() => _subView = _HomeSubView.reports)),
    ],
    SiteRole.resident => <V3QuickPillAction>[
      V3QuickPillAction(label: '+ Buat Laporan', icon: Icons.add_circle_outline, onTap: () => _openSheet(IncidentReportFormSheet(site: _site))),
      V3QuickPillAction(label: 'Peta & Jadwal', icon: Icons.map_outlined, onTap: () => setState(() => _subView = _HomeSubView.residentMapSchedule)),
      V3QuickPillAction(label: 'Laporan', icon: Icons.assignment_outlined, onTap: () => setState(() => _subView = _HomeSubView.reports)),
    ],
  };

  Widget _buildRoleHero({
    required V3HeroMood mood, required PatrolRoundEvaluation currentRound, required List<PatrolRoundEvaluation> rounds,
    required List<Checkpoint> checkpoints, required List<SosEvent> activeSos, required int flaggedCount,
    required OfficerShiftGateState shiftGate,
  }) {
    if (_role == SiteRole.admin) {
      final completed = rounds.where((r) => r.status == PatrolRoundStatus.completed).length;
      return V3AmbientHeroCard(
        mood: mood, eyebrowLabel: 'PENGAWASAN WILAYAH', eyebrowIcon: Icons.shield_outlined,
        trailingBadgeLabel: flaggedCount > 0 ? '$flaggedCount Perlu Tinjauan' : '$completed/${rounds.length} Ronde',
        title: flaggedCount > 0 ? '$flaggedCount check-in menunggu tinjauan pengurus' : 'Operasional patroli wilayah berjalan tertib',
        subtitle: 'Ronde aktif ${currentRound.window.displayRangeLabel} · ${currentRound.verifiedTargetCount}/${currentRound.totalTargetCount} titik selesai.',
        primaryActionLabel: 'Buka Tabel Audit Lengkap', primaryActionIcon: Icons.table_chart_outlined,
        onPrimaryAction: () => setState(() => _subView = _HomeSubView.adminAudit),
      );
    }
    if (_role == SiteRole.officer) {
      if (activeSos.isNotEmpty) {
        final sos = activeSos.first;
        return V3AmbientHeroCard(
          mood: V3HeroMood.activeSosCrimson, eyebrowLabel: sos.isEscalated ? 'ESKALASI DARURAT AKTIF' : 'DARURAT SOS AKTIF',
          eyebrowIcon: Icons.emergency_share_rounded, trailingBadgeLabel: sos.status.labelId,
          title: 'SOS Aktif: ${sos.category.labelId} · ${sos.reporterName ?? 'Warga'}',
          subtitle: sos.addressNote.trim().isNotEmpty
              ? 'Lokasi: ${sos.addressNote} · Ronde aktif ${currentRound.verifiedTargetCount}/${currentRound.totalTargetCount} pos.'
              : 'Segera tanggapi panggilan darurat · Ronde aktif ${currentRound.verifiedTargetCount}/${currentRound.totalTargetCount} pos.',
          primaryActionLabel: 'Tanggapi Darurat SOS', primaryActionIcon: Icons.directions_run_rounded,
          onPrimaryAction: () => _openSosTracker(sos.id),
        );
      }
      if (!shiftGate.canCheckIn) return buildOfficerOffDutyHeroCard(mood: mood, shiftGate: shiftGate);
      final nextTarget = checkpoints.cast<Checkpoint?>().firstWhere((cp) => cp != null && !currentRound.verifiedCheckpointIds.contains(cp.id), orElse: () => null);
      return V3AmbientHeroCard(
        mood: mood, eyebrowLabel: currentRound.window.isPeakNight ? 'JAM RAWAN · RONDE 1 JAM' : 'RONDE AKTIF ${currentRound.window.displayRangeLabel}',
        eyebrowIcon: Icons.nightlight_round, trailingBadgeLabel: '${currentRound.verifiedTargetCount}/${currentRound.totalTargetCount} Pos',
        title: nextTarget != null ? 'Pos berikutnya: ${nextTarget.name}' : 'Semua pos ronde ini telah selesai',
        subtitle: 'Lakukan pindai kode pos dan foto langsung pada setiap titik jaga.',
        primaryActionLabel: 'Pindai Pos Terdekat', primaryActionIcon: Icons.qr_code_scanner_rounded,
        onPrimaryAction: () => _launchScan(checkpoints, nextTarget),
      );
    }
    final summaryById = ref.watch(sitePatrolSummaryProvider(_site.id)).asData?.value ?? const <String, CheckpointPatrolSummary>{};
    final verified24h = checkpoints.where((cp) => (summaryById[cp.id]?.verifiedCount ?? 0) > 0).length;
    final reassurance = checkpoints.isEmpty
        ? 'Belum ada pos patroli aktif yang terdaftar pada wilayah ini.'
        : '$verified24h dari ${checkpoints.length} pos patroli terverifikasi dalam 24 jam terakhir.';
    if (activeSos.isNotEmpty) {
      return V3AmbientHeroCard(
        mood: V3HeroMood.activeSosCrimson, eyebrowLabel: 'DARURAT AKTIF', eyebrowIcon: Icons.emergency_share_rounded,
        trailingBadgeLabel: activeSos.first.status.labelId, title: 'SOS Aktif: ${activeSos.first.category.labelId}',
        subtitle: reassurance, primaryActionLabel: 'Buka Pelacak SOS', primaryActionIcon: Icons.track_changes_outlined,
        onPrimaryAction: () => _openSosTracker(activeSos.first.id),
      );
    }
    return V3AmbientHeroCard(
      mood: mood, eyebrowLabel: currentRound.window.isPeakNight ? 'PATROLI JAM RAWAN' : 'STATUS KEAMANAN',
      eyebrowIcon: Icons.verified_user_outlined, trailingBadgeLabel: 'Ronde ${currentRound.window.shortLabel}',
      title: 'Lingkungan dipantau regu jaga', subtitle: reassurance,
    );
  }

  Widget _buildSubView(BuildContext context) {
    final body = switch (_subView) {
      _HomeSubView.adminAudit => AdminAuditListScreen(siteId: _site.id),
      _HomeSubView.adminCompliance => ComplianceDashboardScreen(siteId: _site.id, siteName: _site.name, onOpenAuditQueue: () => setState(() => _subView = _HomeSubView.adminAudit)),
      _HomeSubView.reports => ReportsHubScreen(activeMembership: widget.activeMembership),
      _HomeSubView.residentMapSchedule => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceSm),
          child: SegmentedButton<_ResidentMapScheduleTab>(
            showSelectedIcon: false, selected: {_residentTab}, onSelectionChanged: (sel) => setState(() => _residentTab = sel.first),
            segments: const [ButtonSegment(value: _ResidentMapScheduleTab.map, label: Text('Peta Pos')), ButtonSegment(value: _ResidentMapScheduleTab.schedule, label: Text('Jadwal Jaga'))],
          ),
        ),
        Expanded(child: _residentTab == _ResidentMapScheduleTab.map ? PatrolMapScreen(activeMembership: widget.activeMembership) : ScheduleHubScreen(activeMembership: widget.activeMembership)),
      ]),
      _HomeSubView.timeline => const SizedBox.shrink(),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ColoredBox(
        color: context.civicTokens.surface,
        child: Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() => _subView = _HomeSubView.timeline), icon: const Icon(Icons.arrow_back_rounded, size: 18), label: const Text('Kembali ke Beranda'))),
      ),
      Expanded(child: body),
    ]);
  }
}
