import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/schedule_repository.dart';
import 'package:ronda_app/domain/services/auto_scheduler_service.dart';
import 'package:ronda_app/presentation/schedule/schedule_hub_screen.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:table_calendar/table_calendar.dart';

class _FakeScheduleRepository implements ScheduleRepository {
  _FakeScheduleRepository({
    List<ShiftTemplate>? templates,
    List<PatrolSchedule>? schedules,
    List<ShiftSwap>? swaps,
    List<ShiftHandover>? handovers,
    this.throwOnWatchSchedules = false,
  }) : _templates = List<ShiftTemplate>.from(templates ?? const []),
       _schedules = List<PatrolSchedule>.from(schedules ?? const []),
       _swaps = List<ShiftSwap>.from(swaps ?? const []),
       _handovers = List<ShiftHandover>.from(handovers ?? const []);

  final List<ShiftTemplate> _templates;
  final List<PatrolSchedule> _schedules;
  final List<ShiftSwap> _swaps;
  final List<ShiftHandover> _handovers;
  final bool throwOnWatchSchedules;

  int autoScheduleCalls = 0;
  int manualShiftCalls = 0;
  int swapRequestCalls = 0;
  int swapRespondCalls = 0;
  int handoverSubmitCalls = 0;
  int handoverAckCalls = 0;

  @override
  Stream<List<ShiftTemplate>> watchShiftTemplates(String siteId) =>
      Stream.value(_templates.where((t) => t.siteId == siteId).toList());

  @override
  Future<ShiftTemplate> saveShiftTemplate({
    String? templateId,
    required String siteId,
    required String name,
    required String startTime,
    required String endTime,
    required bool isOvernight,
    bool isActive = true,
  }) async {
    final tpl = ShiftTemplate(
      id: templateId ?? 'tpl-${_templates.length + 1}',
      siteId: siteId,
      name: name,
      startTime: startTime,
      endTime: endTime,
      isOvernight: isOvernight,
      isActive: isActive,
    );
    _templates.add(tpl);
    return tpl;
  }

  @override
  Stream<List<PatrolSchedule>> watchSchedules({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    if (throwOnWatchSchedules) {
      return Stream<List<PatrolSchedule>>.error(
        const NetworkFailure(message: 'Koneksi terputus saat memuat jadwal.'),
      );
    }
    return Stream.value(_schedules.where((s) => s.siteId == siteId).toList());
  }

  @override
  Future<List<PatrolSchedule>> generateAutoSchedule({
    required String siteId,
    required AutoScheduleConfig config,
  }) async {
    autoScheduleCalls += 1;
    final drafts = AutoSchedulerService.generate(
      siteId: siteId,
      config: config,
      existingSchedules: _schedules,
    );
    final created = <PatrolSchedule>[];
    for (final draft in drafts) {
      final schedule = PatrolSchedule(
        id: 'auto-${_schedules.length + 1}',
        siteId: siteId,
        officerId: draft.officerId,
        templateId: draft.templateId,
        shiftName: draft.shiftName,
        shiftDate: draft.shiftDate,
        startsAt: draft.startsAt,
        endsAt: draft.endsAt,
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 21),
        officerName: draft.officerId == 'off-1' ? 'Petugas Jaga A' : 'Petugas Jaga B',
      );
      _schedules.add(schedule);
      created.add(schedule);
    }
    return created;
  }

  @override
  Future<PatrolSchedule> assignManualShift({
    required String siteId,
    required String officerId,
    String? templateId,
    required String shiftName,
    required DateTime shiftDate,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    manualShiftCalls += 1;
    final created = PatrolSchedule(
      id: 'man-${_schedules.length + 1}',
      siteId: siteId,
      officerId: officerId,
      templateId: templateId,
      shiftName: shiftName,
      shiftDate: shiftDate,
      startsAt: startsAt,
      endsAt: endsAt,
      status: ScheduleStatus.scheduled,
      createdAt: DateTime.utc(2026, 4, 21),
      officerName: officerId == 'off-1' ? 'Petugas Jaga A' : 'Petugas Jaga B',
    );
    _schedules.add(created);
    return created;
  }

  @override
  Future<void> updateScheduleStatus({
    required String scheduleId,
    required ScheduleStatus status,
  }) async {
    final idx = _schedules.indexWhere((s) => s.id == scheduleId);
    if (idx >= 0) {
      _schedules[idx] = _schedules[idx].copyWith(status: status);
    }
  }

  @override
  Future<void> deleteSchedule(String scheduleId) async {
    _schedules.removeWhere((s) => s.id == scheduleId);
  }

  @override
  Stream<List<ShiftSwap>> watchShiftSwaps(String siteId) =>
      Stream.value(_swaps.where((s) => s.siteId == siteId).toList());

  @override
  Future<ShiftSwap> requestShiftSwap({
    required String siteId,
    required String scheduleId,
    required String targetOfficerId,
    String? targetScheduleId,
    required String reason,
  }) async {
    swapRequestCalls += 1;
    final swap = ShiftSwap(
      id: 'swap-${_swaps.length + 1}',
      siteId: siteId,
      scheduleId: scheduleId,
      requesterId: 'off-1',
      targetOfficerId: targetOfficerId,
      targetScheduleId: targetScheduleId,
      reason: reason,
      status: SwapStatus.pending,
      expiresAt: DateTime.utc(2026, 4, 22, 12),
      createdAt: DateTime.utc(2026, 4, 21, 12),
      requesterName: 'Petugas Jaga A',
      targetOfficerName: 'Petugas Jaga B',
    );
    _swaps.insert(0, swap);
    return swap;
  }

  @override
  Future<ShiftSwap> respondShiftSwap({
    required String swapId,
    required bool accept,
  }) async {
    swapRespondCalls += 1;
    final idx = _swaps.indexWhere((s) => s.id == swapId);
    final current = _swaps[idx];
    final updated = ShiftSwap(
      id: current.id,
      siteId: current.siteId,
      scheduleId: current.scheduleId,
      requesterId: current.requesterId,
      targetOfficerId: current.targetOfficerId,
      targetScheduleId: current.targetScheduleId,
      reason: current.reason,
      status: accept ? SwapStatus.accepted : SwapStatus.rejected,
      expiresAt: current.expiresAt,
      respondedAt: DateTime.utc(2026, 4, 21, 13),
      createdAt: current.createdAt,
      requesterName: current.requesterName,
      targetOfficerName: current.targetOfficerName,
    );
    _swaps[idx] = updated;
    return updated;
  }

  @override
  Stream<List<ShiftHandover>> watchHandovers(String siteId) =>
      Stream.value(_handovers.where((h) => h.siteId == siteId).toList());

  @override
  Future<ShiftHandover> submitHandover({
    required String siteId,
    String? fromScheduleId,
    required String summary,
    String assetStatus = '',
    String? localPhotoPath,
    String? clientEventId,
  }) async {
    handoverSubmitCalls += 1;
    final created = ShiftHandover(
      id: 'hand-${_handovers.length + 1}',
      siteId: siteId,
      fromScheduleId: fromScheduleId,
      authorId: 'off-1',
      summary: summary,
      assetStatus: assetStatus,
      photoPath: localPhotoPath,
      createdAt: DateTime.utc(2026, 4, 21, 16),
      authorName: 'Petugas Jaga A',
    );
    _handovers.insert(0, created);
    return created;
  }

  @override
  Future<ShiftHandover> acknowledgeHandover(String handoverId) async {
    handoverAckCalls += 1;
    final idx = _handovers.indexWhere((h) => h.id == handoverId);
    final current = _handovers[idx];
    final updated = ShiftHandover(
      id: current.id,
      siteId: current.siteId,
      fromScheduleId: current.fromScheduleId,
      authorId: current.authorId,
      summary: current.summary,
      assetStatus: current.assetStatus,
      photoPath: current.photoPath,
      acknowledgedBy: 'off-1',
      acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 30),
      createdAt: current.createdAt,
      authorName: current.authorName,
      acknowledgedByName: 'Petugas Jaga A',
    );
    _handovers[idx] = updated;
    return updated;
  }
}

Site _site() => Site(
  id: 'site-1',
  name: 'Perumahan Cendana',
  siteType: SiteType.perumahan,
  addressSummary: 'RW 04 Cendana',
  inviteCode: 'CNDN26',
  requireJoinApproval: true,
  centerLat: -6.2,
  centerLng: 106.8166,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 2,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 4, 1),
);

SiteMembershipWithSite _membership(SiteRole role, String userId) =>
    SiteMembershipWithSite(
      site: _site(),
      membership: SiteMembership(
        id: 'mem-$userId',
        siteId: 'site-1',
        userId: userId,
        role: role,
        status: MembershipStatus.active,
        unitAddress: 'Pos Induk',
        joinedAt: DateTime.utc(2026, 4, 1),
      ),
    );

List<SiteMemberDetail> _staffMembers() => <SiteMemberDetail>[
  SiteMemberDetail(
    membership: SiteMembership(
      id: 'mem-1',
      siteId: 'site-1',
      userId: 'off-1',
      role: SiteRole.officer,
      status: MembershipStatus.active,
      unitAddress: 'Pos Utara',
      joinedAt: DateTime.utc(2026, 4, 1),
    ),
    profile: UserProfile(
      id: 'off-1',
      fullName: 'Petugas Jaga A',
      phoneWhatsapp: '0811111111',
      createdAt: DateTime.utc(2026, 4, 1),
    ),
  ),
  SiteMemberDetail(
    membership: SiteMembership(
      id: 'mem-2',
      siteId: 'site-1',
      userId: 'off-2',
      role: SiteRole.officer,
      status: MembershipStatus.active,
      unitAddress: 'Pos Selatan',
      joinedAt: DateTime.utc(2026, 4, 1),
    ),
    profile: UserProfile(
      id: 'off-2',
      fullName: 'Petugas Jaga B',
      phoneWhatsapp: '0822222222',
      createdAt: DateTime.utc(2026, 4, 1),
    ),
  ),
];

ShiftTemplate _nightTemplate() => const ShiftTemplate(
  id: 'tpl-night',
  siteId: 'site-1',
  name: 'Shift Malam',
  startTime: '22:00',
  endTime: '06:00',
  isOvernight: true,
  isActive: true,
);

void main() {
  final testDate = DateTime(2026, 4, 21);

  testWidgets(
    'Admin uses TableCalendar, runs Auto-Scheduler and Manual Shift sheet cleanly on narrow mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakeScheduleRepository(templates: [_nightTemplate()]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            scheduleRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider('site-1').overrideWith(
              (ref) => Stream.value(_staffMembers()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ScheduleHubScreen(
                activeMembership: _membership(SiteRole.admin, 'admin-1'),
                initialDate: testDate,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TableCalendar<PatrolSchedule>), findsOneWidget);
      expect(find.text('April 2026'), findsOneWidget);
      expect(
        find.text('Belum ada shift patroli pada tanggal ini.'),
        findsOneWidget,
      );

      // Run Auto-Scheduler.
      await tester.tap(find.text('Buat Jadwal Otomatis'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jalankan Auto-Scheduler'));
      await tester.pumpAndSettle();

      expect(repo.autoScheduleCalls, 1);
      expect(find.text('Shift Malam'), findsOneWidget);

      // Add Manual Shift.
      await tester.tap(find.text('Tambah Shift Manual'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Shift'),
        'Shift Tambahan',
      );
      await tester.tap(find.text('Simpan Jadwal Shift'));
      await tester.pumpAndSettle();

      expect(repo.manualShiftCalls, 1);
      await tester.scrollUntilVisible(
        find.text('Shift Tambahan'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Shift Tambahan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Officer requests swap, accepts incoming swap, acknowledges unread handover, and composes handover in Dark Mode',
    (tester) async {
      final ownShift = PatrolSchedule(
        id: 'sch-1',
        siteId: 'site-1',
        officerId: 'off-1',
        shiftName: 'Shift Malam',
        shiftDate: testDate,
        startsAt: DateTime.utc(2026, 4, 21, 15, 0),
        endsAt: DateTime.utc(2026, 4, 21, 23, 0),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
        officerName: 'Petugas Jaga A',
      );
      final incomingSwap = ShiftSwap(
        id: 'swap-in',
        siteId: 'site-1',
        scheduleId: 'sch-2',
        requesterId: 'off-2',
        targetOfficerId: 'off-1',
        reason: 'Ada agenda keluarga mendadak',
        status: SwapStatus.pending,
        expiresAt: DateTime.utc(2026, 4, 22, 12),
        createdAt: DateTime.utc(2026, 4, 21, 10),
        requesterName: 'Petugas Jaga B',
        targetOfficerName: 'Petugas Jaga A',
      );
      final unreadHandover = ShiftHandover(
        id: 'hand-1',
        siteId: 'site-1',
        authorId: 'off-2',
        summary: 'Pintu gerbang selatan sudah dikunci ganda pukul 22.15.',
        assetStatus: '2 HT aktif, 1 senter penuh',
        createdAt: DateTime.utc(2026, 4, 21, 14, 0),
        authorName: 'Petugas Jaga B',
      );
      final repo = _FakeScheduleRepository(
        schedules: [ownShift],
        swaps: [incomingSwap],
        handovers: [unreadHandover],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            scheduleRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider('site-1').overrideWith(
              (ref) => Stream.value(_staffMembers()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ScheduleHubScreen(
                activeMembership: _membership(SiteRole.officer, 'off-1'),
                initialDate: testDate,
                handoverPhotoPicker: () async => '/tmp/pos_handover.jpg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Request peer swap on own shift.
      await tester.scrollUntilVisible(
        find.text('Ajukan Tukar Shift'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Ajukan Tukar Shift'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alasan Tukar Shift'),
        'Perlu antar orang tua ke klinik',
      );
      await tester.tap(find.text('Kirim Pengajuan Tukar'));
      await tester.pumpAndSettle();
      expect(repo.swapRequestCalls, 1);

      // Accept incoming swap request.
      await tester.scrollUntilVisible(
        find.text('Terima'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Terima'));
      await tester.pumpAndSettle();
      expect(repo.swapRespondCalls, 1);
      expect(find.text('Diterima'), findsOneWidget);

      // Switch to Buku Mutasi (shows unread badge count 1).
      await tester.tap(find.text('Buku Mutasi (1)'));
      await tester.pumpAndSettle();
      expect(
        find.text('Serah Terima Shift Menunggu Konfirmasi'),
        findsOneWidget,
      );

      // Confirm shift handover receipt.
      await tester.tap(find.text('Konfirmasi Terima Shift').first);
      await tester.pumpAndSettle();
      expect(repo.handoverAckCalls, 1);
      expect(
        find.text('Serah Terima Shift Menunggu Konfirmasi'),
        findsNothing,
      );

      // Compose new Buku Mutasi note with photo attachment.
      await tester.tap(find.text('Tulis Catatan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ringkasan Kondisi Shift (Wajib)'),
        'Patroli 4 pos aman, lampu jalan blok B menyala normal.',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Status Aset & Kunci (Opsional)'),
        '2 HT, 1 senter, kunci gerbang lengkap',
      );
      await tester.tap(find.text('Lampirkan Foto Kondisi Pos'));
      await tester.pumpAndSettle();
      expect(find.text('Foto Terlampir (Ganti)'), findsOneWidget);
      await tester.tap(find.text('Kirim Serah Terima'));
      await tester.pumpAndSettle();

      expect(repo.handoverSubmitCalls, 1);
      expect(find.text('Lampiran foto kondisi pos tersedia'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Resident RoleShell switches Peta Pos / Jadwal Jaga read-only and ScheduleCalendarView handles error state',
    (tester) async {
      final residentMembership = _membership(SiteRole.resident, 'res-1');
      final repo = _FakeScheduleRepository(
        schedules: [
          PatrolSchedule(
            id: 'sch-res',
            siteId: 'site-1',
            officerId: 'off-1',
            shiftName: 'Shift Malam',
            shiftDate: DateTime.now(),
            startsAt: DateTime.now().toUtc(),
            endsAt: DateTime.now().toUtc().add(const Duration(hours: 8)),
            status: ScheduleStatus.scheduled,
            createdAt: DateTime.utc(2026, 4, 20),
            officerName: 'Petugas Jaga A',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(residentMembership),
            scheduleRepositoryProvider.overrideWithValue(repo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RoleShell(role: SiteRole.resident),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Peta & Jadwal'));
      await tester.pumpAndSettle();
      expect(find.text('Peta Pos'), findsOneWidget);
      expect(find.text('Jadwal Jaga'), findsOneWidget);

      await tester.tap(find.text('Jadwal Jaga'));
      await tester.pumpAndSettle();
      expect(find.byType(TableCalendar<PatrolSchedule>), findsOneWidget);
      expect(find.text('Buat Jadwal Otomatis'), findsNothing);
      expect(find.text('Ajukan Tukar Shift'), findsNothing);
      expect(find.text('Buku Mutasi'), findsNothing);

      // Error state verification in a fresh ProviderScope.
      final failingRepo = _FakeScheduleRepository(throwOnWatchSchedules: true);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [scheduleRepositoryProvider.overrideWithValue(failingRepo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ScheduleHubScreen(
                activeMembership: residentMembership,
                initialDate: testDate,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gagal memuat jadwal patroli'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
