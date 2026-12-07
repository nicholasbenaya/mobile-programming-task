import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/schedule.dart';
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
    this.templatesLoadGate,
  }) : _templates = List<ShiftTemplate>.from(templates ?? const []),
       _schedules = List<PatrolSchedule>.from(schedules ?? const []),
       _swaps = List<ShiftSwap>.from(swaps ?? const []),
       _handovers = List<ShiftHandover>.from(handovers ?? const []);

  final List<ShiftTemplate> _templates;
  final List<PatrolSchedule> _schedules;
  final List<ShiftSwap> _swaps;
  final List<ShiftHandover> _handovers;
  final bool throwOnWatchSchedules;
  final Completer<void>? templatesLoadGate;

  int autoScheduleCalls = 0;
  AutoScheduleConfig? lastAutoConfig;
  int manualShiftCalls = 0;
  String? lastManualOfficerId;
  String? lastManualTemplateId;
  int saveTemplateCalls = 0;
  final List<String> deactivatedTemplateIds = <String>[];
  int swapRequestCalls = 0;
  String? lastSwapTargetOfficerId;
  String? lastSwapTargetScheduleId;
  int swapRespondCalls = 0;
  int handoverSubmitCalls = 0;
  int handoverAckCalls = 0;

  @override
  Stream<List<ShiftTemplate>> watchShiftTemplates(String siteId) async* {
    if (templatesLoadGate != null && !templatesLoadGate!.isCompleted) {
      await templatesLoadGate!.future;
    }
    yield _templates.where((t) => t.siteId == siteId).toList();
  }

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
    saveTemplateCalls += 1;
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
  Future<void> deactivateShiftTemplate(String templateId) async {
    deactivatedTemplateIds.add(templateId);
    _templates.removeWhere((t) => t.id == templateId);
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
    lastAutoConfig = config;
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
        officerName: draft.officerId == 'off-1'
            ? 'Petugas Jaga A'
            : 'Petugas Jaga B',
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
    lastManualOfficerId = officerId;
    lastManualTemplateId = templateId;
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
    lastSwapTargetOfficerId = targetOfficerId;
    lastSwapTargetScheduleId = targetScheduleId;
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
      createdAt: DateTime.utc(2026, 4, 21, 22, 45),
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
    'Admin sees 2j/1j cadence banner, runs multi-officer Auto-Scheduler (Regu 2 Petugas) and Manual Shift on 390x844',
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
      expect(find.text('Pola Jaga 8 Jam x 3 Regu Berkelanjutan'), findsOneWidget);
      expect(find.textContaining('2j Normal / 1j Rawan'), findsOneWidget);
      expect(find.text('April 2026'), findsOneWidget);
      expect(
        find.text('Belum ada shift patroli pada tanggal ini.'),
        findsOneWidget,
      );

      // Run V3 Penyusun Jadwal Otomatis (defaults to 2 petugas per shift).
      await tester.tap(find.text('Penyusun Jadwal Otomatis'));
      await tester.pumpAndSettle();
      expect(find.text('Jumlah Petugas per Shift'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Susun Jadwal Regu Otomatis'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Susun Jadwal Regu Otomatis'));
      await tester.pumpAndSettle();

      expect(repo.autoScheduleCalls, 1);
      expect(repo.lastAutoConfig?.officersPerShift, 2);
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      final listScrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Shift Malam'),
        200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Shift Malam'), findsOneWidget);
      expect(find.text('Regu 2 Petugas'), findsOneWidget);

      // Add Manual Shift on a non-overlapping daytime slot (08:00-16:00).
      await tester.scrollUntilVisible(
        find.text('Tambah Shift Manual'),
        -200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah Shift Manual'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Shift'),
        'Shift Siang Tambahan',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mulai (HH:mm)'),
        '08:00',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Selesai (HH:mm)'),
        '16:00',
      );
      await tester.ensureVisible(
        find.text('Lintas Malam (berakhir keesokan hari)'),
      );
      await tester.tap(find.text('Lintas Malam (berakhir keesokan hari)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Simpan Jadwal Shift'));
      await tester.tap(find.text('Simpan Jadwal Shift'));
      await tester.pumpAndSettle();

      expect(repo.manualShiftCalls, 1);
      await tester.scrollUntilVisible(
        find.text('Shift Siang Tambahan'),
        200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Shift Siang Tambahan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Officer requests >= H-3j swap, accepts incoming swap, sees 15-30m Buku Mutasi window, acknowledges & composes in Dark Mode',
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
      // 5 hours before shift start so >= 3h peer swap rule passes cleanly.
      var simulatedNowUtc = DateTime.utc(2026, 4, 21, 10, 0);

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
                nowProvider: () => simulatedNowUtc,
                handoverPhotoPicker: () async => '/tmp/pos_handover.jpg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Request peer swap on own shift.
      await tester.ensureVisible(find.text('Ajukan Tukar Jaga'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajukan Tukar Jaga'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('minimal 3 jam sebelum shift dimulai'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alasan Tukar Jaga'),
        'Perlu antar orang tua ke klinik',
      );
      await tester.ensureVisible(find.text('Kirim Pengajuan Tukar'));
      await tester.tap(find.text('Kirim Pengajuan Tukar'));
      await tester.pumpAndSettle();
      expect(repo.swapRequestCalls, 1);

      // Accept incoming swap request.
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Terima Tukar Jaga'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima Tukar Jaga'));
      await tester.pumpAndSettle();
      expect(repo.swapRespondCalls, 1);
      expect(find.text('Diterima'), findsOneWidget);

      // Advance clock into 15-30m end-of-shift compose window (20 min before 23:00 UTC) and switch to Buku Mutasi.
      simulatedNowUtc = DateTime.utc(2026, 4, 21, 22, 40);
      await tester.tap(find.text('Buku Mutasi (1)'));
      await tester.pumpAndSettle();
      expect(
        find.text('Buku Mutasi Regu · 15 - 30 Menit Akhir Shift'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Shift Anda berakhir dalam 20 menit'),
        findsOneWidget,
      );
      expect(
        find.text('Serah Terima Regu Menunggu Konfirmasi'),
        findsOneWidget,
      );

      // Confirm shift handover receipt.
      await tester.tap(find.text('Konfirmasi Terima Tugas Regu').first);
      await tester.pumpAndSettle();
      expect(repo.handoverAckCalls, 1);
      expect(
        find.text('Serah Terima Regu Menunggu Konfirmasi'),
        findsNothing,
      );

      // Compose new Buku Mutasi note with photo attachment.
      await tester.tap(find.text('Tulis Buku Mutasi'));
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
      await tester.tap(find.text('Simpan & Serahkan Tugas'));
      await tester.pumpAndSettle();

      expect(repo.handoverSubmitCalls, 1);
      expect(find.text('Lampiran foto kondisi pos tersedia'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Resident RoleShell opens read-only Jadwal tab and ScheduleCalendarView handles error state cleanly',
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

      await tester.tap(find.byKey(const ValueKey<String>('dock-tab-jadwal')));
      await tester.pumpAndSettle();
      expect(find.byType(TableCalendar<PatrolSchedule>), findsOneWidget);
      expect(find.text('Penyusun Jadwal Otomatis'), findsNothing);
      expect(find.text('Ajukan Tukar Jaga'), findsNothing);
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

  testWidgets(
    'Regression: ManualShiftSheet survives async loading-to-data transition, template pick, and submit pop cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final membersCompleter = Completer<List<SiteMemberDetail>>();
      final templatesGate = Completer<void>();
      const morningTemplate = ShiftTemplate(
        id: 'tpl-morning',
        siteId: 'site-1',
        name: 'Shift Pagi',
        startTime: '06:00',
        endTime: '14:00',
        isOvernight: false,
        isActive: true,
      );
      final repo = _FakeScheduleRepository(
        templates: [morningTemplate, _nightTemplate()],
        templatesLoadGate: templatesGate,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            scheduleRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider('site-1').overrideWith(
              (ref) async* {
                yield await membersCompleter.future;
              },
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

      await tester.tap(find.text('Tambah Shift Manual'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Petugas Patroli'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Transition both providers from AsyncLoading to AsyncData while sheet is open.
      membersCompleter.complete(_staffMembers());
      templatesGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Petugas Jaga A'), findsOneWidget);
      expect(find.text('Kustom'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Kustom'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shift Pagi (06:00 - 14:00)').last);
      await tester.pumpAndSettle();
      expect(find.text('Shift Pagi'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Simpan Jadwal Shift'));
      await tester.tap(find.text('Simpan Jadwal Shift'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      expect(repo.manualShiftCalls, 1);
      expect(repo.lastManualOfficerId, 'off-1');
      expect(repo.lastManualTemplateId, 'tpl-morning');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Regression: AutoScheduleSheet handles async loading-to-data, QuickShiftTemplateDialog Cancel/Save, and submit pop cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final membersCompleter = Completer<List<SiteMemberDetail>>();
      final templatesGate = Completer<void>();
      final repo = _FakeScheduleRepository(
        templates: [_nightTemplate()],
        templatesLoadGate: templatesGate,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            scheduleRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider('site-1').overrideWith(
              (ref) async* {
                yield await membersCompleter.future;
              },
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

      await tester.tap(find.text('Penyusun Jadwal Otomatis'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Petugas Terlibat (0)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      membersCompleter.complete(_staffMembers());
      templatesGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Petugas Terlibat (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open quick template dialog and cancel during exit animation check.
      await tester.tap(find.text('Template Baru'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Shift'),
        'Batal Uji',
      );
      await tester.tap(find.text('Batal'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      // Open quick template dialog and save, verifying no controller disposal crash while closing.
      await tester.tap(find.text('Template Baru'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Shift'),
        'Shift Pagi Cepat',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Jam Mulai (HH:mm)'),
        '06:00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Jam Selesai (HH:mm)'),
        '14:00',
      );
      await tester.tap(find.text('Simpan Template'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('Shift Pagi Cepat (06:00 - 14:00)'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Susun Jadwal Regu Otomatis'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Susun Jadwal Regu Otomatis'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      expect(repo.autoScheduleCalls, 1);
      expect(
        repo.lastAutoConfig?.templates.any((t) => t.name == 'Shift Pagi Cepat'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Regression: ShiftSwapRequestSheet handles async loading-to-data and switching Rekan Pengganti after reciprocal shift selection',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final membersCompleter = Completer<List<SiteMemberDetail>>();
      final ownShift = PatrolSchedule(
        id: 'sch-own',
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
      final peerAShift = PatrolSchedule(
        id: 'sch-peer-a',
        siteId: 'site-1',
        officerId: 'off-2',
        shiftName: 'Shift Pagi Rekan',
        shiftDate: DateTime(2026, 4, 23),
        startsAt: DateTime.utc(2026, 4, 22, 23, 0),
        endsAt: DateTime.utc(2026, 4, 23, 7, 0),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
        officerName: 'Petugas Jaga B',
      );
      final thirdOfficer = SiteMemberDetail(
        membership: SiteMembership(
          id: 'mem-3',
          siteId: 'site-1',
          userId: 'off-3',
          role: SiteRole.officer,
          status: MembershipStatus.active,
          unitAddress: 'Pos Timur',
          joinedAt: DateTime.utc(2026, 4, 1),
        ),
        profile: UserProfile(
          id: 'off-3',
          fullName: 'Petugas Jaga C',
          phoneWhatsapp: '0833333333',
          createdAt: DateTime.utc(2026, 4, 1),
        ),
      );
      final repo = _FakeScheduleRepository(schedules: [ownShift, peerAShift]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            scheduleRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider('site-1').overrideWith(
              (ref) async* {
                yield await membersCompleter.future;
              },
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ScheduleHubScreen(
                activeMembership: _membership(SiteRole.officer, 'off-1'),
                initialDate: testDate,
                nowProvider: () => DateTime.utc(2026, 4, 21, 10, 0),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Ajukan Tukar Jaga'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajukan Tukar Jaga'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.text('Belum ada rekan petugas aktif lain di wilayah ini.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      membersCompleter.complete([..._staffMembers(), thirdOfficer]);
      await tester.pumpAndSettle();
      expect(find.text('Petugas Jaga B'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Select Peer A's reciprocal shift, then switch Rekan Pengganti to Peer B (no shifts).
      await tester.tap(find.text('Alihkan 1 Arah (Tanpa Tukar Balik)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shift Pagi Rekan · 23 April 2026').last);
      await tester.pumpAndSettle();
      expect(find.text('Shift Pagi Rekan · 23 April 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Petugas Jaga B'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Petugas Jaga C').last);
      await tester.pumpAndSettle();
      expect(find.text('Petugas Jaga C'), findsOneWidget);
      expect(find.text('Alihkan 1 Arah (Tanpa Tukar Balik)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Alasan Tukar Jaga'),
        'Keperluan keluarga mendesak',
      );
      await tester.ensureVisible(find.text('Kirim Pengajuan Tukar'));
      await tester.tap(find.text('Kirim Pengajuan Tukar'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      expect(repo.swapRequestCalls, 1);
      expect(repo.lastSwapTargetOfficerId, 'off-3');
      expect(repo.lastSwapTargetScheduleId, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PBA-T02 Poin 1: Shift template presets, HH:mm formatting without :00, auto-overnight, and delete confirmation in Auto & Manual sheets',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Start empty so Admin can test seeding standard Shift Pagi / Shift Sore / Shift Malam presets.
      final repo = _FakeScheduleRepository();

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

      // 1. Seed 3 standard presets via AutoScheduleSheet.
      await tester.tap(find.text('Penyusun Jadwal Otomatis'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Muat 3 Shift Standar (06:00 / 14:00 / 22:00)'));
      await tester.pumpAndSettle();

      expect(repo.saveTemplateCalls, 3);
      expect(find.text('Shift Pagi (06:00 - 14:00)'), findsOneWidget);
      expect(find.text('Shift Sore (14:00 - 22:00)'), findsOneWidget);
      expect(find.text('Shift Malam (22:00 - 06:00)'), findsOneWidget);
      expect(find.textContaining('Regu Pagi'), findsNothing);

      // 2. Quick template dialog starts empty with 14:00-22:00 and auto-enables overnight when end <= start.
      await tester.tap(find.text('Template Baru'));
      await tester.pumpAndSettle();
      final nameField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Nama Shift'),
      );
      expect(nameField.controller?.text, isEmpty);
      expect(nameField.decoration?.hintText, 'Contoh: Shift Tambahan Sore');
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Shift'),
        'Shift Lembur',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Jam Mulai (HH:mm)'),
        '23:00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Jam Selesai (HH:mm)'),
        '05:00',
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      await tester.tap(find.text('Simpan Template'));
      await tester.pumpAndSettle();
      expect(find.text('Shift Lembur (23:00 - 05:00)'), findsOneWidget);

      // 3. Delete Shift Lembur chip via confirmation dialog.
      final lemburChip = find.ancestor(
        of: find.text('Shift Lembur (23:00 - 05:00)'),
        matching: find.byType(InputChip),
      );
      await tester.tap(
        find.descendant(of: lemburChip, matching: find.byIcon(Icons.close_rounded)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hapus Template Shift?'), findsOneWidget);
      await tester.tap(find.text('Hapus Template'));
      await tester.pumpAndSettle();

      expect(repo.deactivatedTemplateIds, hasLength(1));
      expect(find.text('Shift Lembur (23:00 - 05:00)'), findsNothing);

      // Close AutoScheduleSheet and verify ManualShiftSheet default name, HH:mm stripping, and delete button.
      Navigator.of(tester.element(find.text('Penyusun Jadwal Otomatis').last)).pop();
      await tester.pumpAndSettle();

      // Inject a template with SQL :00 seconds and invalidate provider so ManualShiftSheet reads it.
      await repo.saveShiftTemplate(
        templateId: 'tpl-sql-sec',
        siteId: 'site-1',
        name: 'Shift Subuh',
        startTime: '04:00:00',
        endTime: '08:00:00',
        isOvernight: false,
      );
      ProviderScope.containerOf(
        tester.element(find.byType(ScheduleHubScreen)),
      ).invalidate(siteShiftTemplatesProvider('site-1'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah Shift Manual'));
      await tester.pumpAndSettle();
      expect(find.text('Shift Malam'), findsOneWidget);
      expect(find.text('Regu Malam'), findsNothing);

      await tester.tap(find.text('Kustom'));
      await tester.pumpAndSettle();
      expect(find.text('Shift Subuh (04:00 - 08:00)'), findsWidgets);
      await tester.tap(find.text('Shift Subuh (04:00 - 08:00)').last);
      await tester.pumpAndSettle();

      // Applied text fields must strip :00 seconds.
      expect(find.text('04:00'), findsOneWidget);
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('04:00:00'), findsNothing);

      // Delete selected template via IconButton beside dropdown.
      await tester.tap(find.byTooltip('Hapus Template Shift'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Template Shift?'), findsOneWidget);
      await tester.tap(find.text('Hapus Template'));
      await tester.pumpAndSettle();

      expect(repo.deactivatedTemplateIds, contains('tpl-sql-sec'));
      expect(tester.takeException(), isNull);
    },
  );

  group('OfficerShiftGate evaluator, 30s ticker & RoleShell resume refresh', () {
    test('evaluateOfficerShiftGate enforces [-30m, +30m] active, [-30m, +60m] completed, nextUpcoming, and officer isolation', () {
      final shiftA = PatrolSchedule(
        id: 'sch-a',
        siteId: 'site-1',
        officerId: 'off-1',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 4, 21),
        startsAt: DateTime.utc(2026, 4, 21, 15, 0),
        endsAt: DateTime.utc(2026, 4, 21, 23, 0),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
      );
      final peerShift = PatrolSchedule(
        id: 'sch-peer',
        siteId: 'site-1',
        officerId: 'off-2',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 4, 21),
        startsAt: DateTime.utc(2026, 4, 21, 15, 0),
        endsAt: DateTime.utc(2026, 4, 21, 23, 0),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
      );

      // 31 minutes before start -> off-duty with nextUpcomingShift populated.
      final beforeWindow = evaluateOfficerShiftGate(
        schedules: [shiftA, peerShift],
        officerId: 'off-1',
        nowUtc: DateTime.utc(2026, 4, 21, 14, 29),
      );
      expect(beforeWindow.canCheckIn, isFalse);
      expect(beforeWindow.activeShift, isNull);
      expect(beforeWindow.recentlyCompletedShift, isNull);
      expect(beforeWindow.nextUpcomingShift?.id, 'sch-a');

      // Exactly 30 minutes before start -> activeShift open.
      final atOpen = evaluateOfficerShiftGate(
        schedules: [shiftA, peerShift],
        officerId: 'off-1',
        nowUtc: DateTime.utc(2026, 4, 21, 14, 30),
      );
      expect(atOpen.canCheckIn, isTrue);
      expect(atOpen.activeShift?.id, 'sch-a');

      // Exactly 30 minutes after end -> still active; 31 minutes after end -> closed.
      expect(
        evaluateOfficerShiftGate(
          schedules: [shiftA],
          officerId: 'off-1',
          nowUtc: DateTime.utc(2026, 4, 21, 23, 30),
        ).canCheckIn,
        isTrue,
      );
      expect(
        evaluateOfficerShiftGate(
          schedules: [shiftA],
          officerId: 'off-1',
          nowUtc: DateTime.utc(2026, 4, 21, 23, 31),
        ).canCheckIn,
        isFalse,
      );

      // Completed shift closes check-in immediately and populates recentlyCompletedShift up to endsAt + 60m.
      final completedA = shiftA.copyWith(
        status: ScheduleStatus.completed,
        updatedAt: DateTime.utc(2026, 4, 21, 18, 0),
      );
      final completedGate = evaluateOfficerShiftGate(
        schedules: [completedA, peerShift],
        officerId: 'off-1',
        nowUtc: DateTime.utc(2026, 4, 21, 23, 59),
      );
      expect(completedGate.canCheckIn, isFalse);
      expect(completedGate.activeShift, isNull);
      expect(completedGate.recentlyCompletedShift?.id, 'sch-a');

      // Past endsAt + 60m -> recentlyCompletedShift clears.
      final afterCompletedGrace = evaluateOfficerShiftGate(
        schedules: [completedA],
        officerId: 'off-1',
        nowUtc: DateTime.utc(2026, 4, 22, 0, 1),
      );
      expect(afterCompletedGrace.recentlyCompletedShift, isNull);

      // Peer officer schedule never unlocks off-1.
      final peerOnly = evaluateOfficerShiftGate(
        schedules: [peerShift],
        officerId: 'off-1',
        nowUtc: DateTime.utc(2026, 4, 21, 18, 0),
      );
      expect(peerOnly.canCheckIn, isFalse);
    });

    testWidgets(
      'officerShiftGateProvider auto-updates on 30s ticker and RoleShell resume with zero leaked timers',
      (tester) async {
        final officerMembership = _membership(SiteRole.officer, 'off-1');
        var clockNowUtc = DateTime.utc(2026, 4, 21, 14, 29, 45);
        final upcomingShift = PatrolSchedule(
          id: 'sch-tick',
          siteId: 'site-1',
          officerId: 'off-1',
          shiftName: 'Shift Malam',
          shiftDate: DateTime.utc(2026, 4, 21),
          startsAt: DateTime.utc(2026, 4, 21, 15, 0),
          endsAt: DateTime.utc(2026, 4, 21, 23, 0),
          status: ScheduleStatus.scheduled,
          createdAt: DateTime.utc(2026, 4, 20),
        );
        final repo = _FakeScheduleRepository(schedules: [upcomingShift]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeMembershipProvider.overrideWithValue(officerMembership),
              scheduleRepositoryProvider.overrideWithValue(repo),
              scheduleClockProvider.overrideWithValue(() => clockNowUtc),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((ref) => Stream.value(const <Checkpoint>[])),
              sitePatrolSummaryProvider('site-1').overrideWith(
                (ref) async => const <String, CheckpointPatrolSummary>{},
              ),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: RoleShell(
                role: SiteRole.officer,
                nowProvider: () => clockNowUtc,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 15 seconds before shift check-in window opens -> off-duty card visible.
        expect(find.text('Di Luar Jam Tugas Shift'), findsOneWidget);
        expect(find.text('Pindai Pos Terdekat'), findsNothing);

        // Advance clock by 30 seconds and trigger 30s periodic ticker -> unlocks automatically.
        clockNowUtc = DateTime.utc(2026, 4, 21, 14, 30, 15);
        await tester.pump(const Duration(seconds: 30));
        await tester.pumpAndSettle();
        expect(find.text('Pindai Pos Terdekat'), findsOneWidget);
        expect(find.text('Di Luar Jam Tugas Shift'), findsNothing);

        // Admin marks shift completed; RoleShell app resume refreshes gate immediately.
        await repo.updateScheduleStatus(
          scheduleId: 'sch-tick',
          status: ScheduleStatus.completed,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.text('Shift Jaga Telah Diselesaikan'), findsOneWidget);
        expect(find.text('Pindai Pos Terdekat'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
