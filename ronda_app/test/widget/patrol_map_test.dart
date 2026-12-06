import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/checkpoint_repository.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/presentation/map/qr_poster_exporter.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

class FakeCheckpointRepository implements CheckpointRepository {
  FakeCheckpointRepository({
    List<Checkpoint>? initialCheckpoints,
    List<CheckpointPatrolSummary>? initialSummary,
  }) : _checkpoints = List<Checkpoint>.from(initialCheckpoints ?? const <Checkpoint>[]),
       _summaries = List<CheckpointPatrolSummary>.from(initialSummary ?? const <CheckpointPatrolSummary>[]);

  final List<Checkpoint> _checkpoints;
  final List<CheckpointPatrolSummary> _summaries;
  final _controller = StreamController<List<Checkpoint>>.broadcast();

  int createCalls = 0;
  int updateCalls = 0;
  int deactivateCalls = 0;
  int regenerateCalls = 0;
  Checkpoint? lastCreated;

  void dispose() => _controller.close();

  void _emit() => _controller.add(List<Checkpoint>.unmodifiable(_checkpoints));

  @override
  Stream<List<Checkpoint>> watchCheckpoints(String siteId, {bool activeOnly = false}) async* {
    List<Checkpoint> filter(List<Checkpoint> source) =>
        source.where((cp) => cp.siteId == siteId && (!activeOnly || cp.isActive)).toList(growable: false);
    yield filter(_checkpoints);
    await for (final snapshot in _controller.stream) {
      yield filter(snapshot);
    }
  }

  @override
  Future<Checkpoint> createCheckpoint({
    required String siteId,
    required String code,
    required String name,
    String description = '',
    required double latitude,
    required double longitude,
    int radiusMeters = 30,
    int sortOrder = 0,
    String? targetTimeLocal,
  }) async {
    createCalls++;
    final cp = Checkpoint(
      id: 'cp-${_checkpoints.length + 1}',
      siteId: siteId,
      code: code.toUpperCase(),
      name: name,
      description: description,
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
      sortOrder: sortOrder,
      targetTimeLocal: targetTimeLocal,
      qrTokenVersion: 1,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    lastCreated = cp;
    _checkpoints.add(cp);
    _emit();
    return cp;
  }

  @override
  Future<Checkpoint> updateCheckpoint({
    required String checkpointId,
    String? code,
    String? name,
    String? description,
    double? latitude,
    double? longitude,
    int? radiusMeters,
    int? sortOrder,
    String? targetTimeLocal,
    bool clearTargetTimeLocal = false,
    bool? isActive,
  }) async {
    updateCalls++;
    final index = _checkpoints.indexWhere((cp) => cp.id == checkpointId);
    final updated = _checkpoints[index].copyWith(
      code: code,
      name: name,
      description: description,
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
      sortOrder: sortOrder,
      targetTimeLocal: targetTimeLocal,
      clearTargetTimeLocal: clearTargetTimeLocal,
      isActive: isActive,
    );
    _checkpoints[index] = updated;
    _emit();
    return updated;
  }

  @override
  Future<void> deactivateCheckpoint(String checkpointId) async {
    deactivateCalls++;
    await updateCheckpoint(checkpointId: checkpointId, isActive: false);
  }

  @override
  Future<CheckpointQrPayload> getAdminQrPayload(String checkpointId) async {
    final cp = _checkpoints.firstWhere((item) => item.id == checkpointId);
    return CheckpointQrPayload(
      checkpointId: cp.id,
      siteId: cp.siteId,
      code: cp.code,
      name: cp.name,
      qrTokenVersion: cp.qrTokenVersion,
      qrPayload: 'RD1|${cp.siteId}|${cp.id}|${cp.qrTokenVersion}|${'a' * 64}',
    );
  }

  @override
  Future<CheckpointQrPayload> regenerateQrToken(String checkpointId) async {
    regenerateCalls++;
    final index = _checkpoints.indexWhere((cp) => cp.id == checkpointId);
    final updated = _checkpoints[index].copyWith(qrTokenVersion: _checkpoints[index].qrTokenVersion + 1);
    _checkpoints[index] = updated;
    _emit();
    return getAdminQrPayload(checkpointId);
  }

  @override
  Future<List<CheckpointPatrolSummary>> fetchPatrolSummary({required String siteId, DateTime? since}) async => _summaries;
}

class FakeQrPosterExporter implements QrPosterExporter {
  int pdfShareCalls = 0;
  int pngShareCalls = 0;

  @override
  Future<void> sharePdfPoster({required Site site, required Checkpoint checkpoint, required CheckpointQrPayload payload}) async {
    pdfShareCalls++;
  }

  @override
  Future<void> sharePngPoster({required Site site, required Checkpoint checkpoint, required Uint8List pngBytes}) async {
    pngShareCalls++;
  }
}

const String _siteId = '11111111-1111-1111-1111-111111111111';

Site _sampleSite() => Site(
  id: _siteId,
  name: 'Perumahan Taman Surya',
  siteType: SiteType.perumahan,
  addressSummary: 'Surabaya Barat',
  inviteCode: 'SURYA001',
  requireJoinApproval: true,
  centerLat: -7.28251,
  centerLng: 112.79548,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 3,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 1, 1),
);

SiteMembershipWithSite _membershipFor(SiteRole role) => SiteMembershipWithSite(
  membership: SiteMembership(
    id: 'mem-${role.value}',
    siteId: _siteId,
    userId: 'user-${role.value}',
    role: role,
    status: MembershipStatus.active,
    unitAddress: 'Blok A No. 1',
    joinedAt: DateTime.utc(2026, 1, 1),
  ),
  site: _sampleSite(),
);

Checkpoint _sampleCheckpoint({
  String id = '22222222-2222-2222-2222-222222222222',
  String code = 'POS-01',
  String name = 'Pos Gerbang Utama',
  double lat = -7.28251,
  double lng = 112.79548,
  bool isActive = true,
  String? targetTimeLocal,
}) => Checkpoint(
  id: id,
  siteId: _siteId,
  code: code,
  name: name,
  description: 'Tempel stiker QR di sisi dalam pos jaga.',
  latitude: lat,
  longitude: lng,
  radiusMeters: 30,
  sortOrder: 0,
  targetTimeLocal: targetTimeLocal,
  qrTokenVersion: 1,
  isActive: isActive,
  createdAt: DateTime.utc(2026, 1, 1),
);

EmptyHouseWatch _sampleEmptyHouse({required String residentId}) => EmptyHouseWatch(
  id: 'watch-1',
  siteId: _siteId,
  residentId: residentId,
  houseLabel: 'Blok C No. 12',
  latitude: -7.28265,
  longitude: 112.79565,
  startDate: DateTime.utc(2026, 11, 28),
  endDate: DateTime.utc(2026, 12, 2),
  emergencyContact: '08123456789',
  notes: 'Lampu teras menyala otomatis.',
  status: EmptyHouseStatus.active,
  createdAt: DateTime.utc(2026, 11, 27),
);

void main() {
  Future<void> setViewport(WidgetTester tester, {required double width, required double height}) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('Checkpoint visual status & PDF poster bytes', () {
    test('resolveCheckpointVisualStatus handles V3 round verification & legacy states', () {
      final now = DateTime(2026, 11, 29, 22, 15);
      final cpNoTarget = _sampleCheckpoint();
      final cpActive = _sampleCheckpoint(targetTimeLocal: '22:30');
      final cpMissed = _sampleCheckpoint(targetTimeLocal: '20:00');
      final cpUpcoming = _sampleCheckpoint(targetTimeLocal: '23:30');
      final cpInactive = _sampleCheckpoint(isActive: false);

      expect(
        resolveCheckpointVisualStatus(checkpoint: cpNoTarget, isVerifiedInCurrentRound: true, now: now),
        CheckpointVisualStatus.verified,
      );
      expect(resolveCheckpointVisualStatus(checkpoint: cpNoTarget, now: now), CheckpointVisualStatus.activeWindow);
      expect(resolveCheckpointVisualStatus(checkpoint: cpActive, now: now), CheckpointVisualStatus.activeWindow);
      expect(resolveCheckpointVisualStatus(checkpoint: cpMissed, now: now), CheckpointVisualStatus.missed);
      expect(resolveCheckpointVisualStatus(checkpoint: cpUpcoming, now: now), CheckpointVisualStatus.upcoming);
      expect(resolveCheckpointVisualStatus(checkpoint: cpInactive, now: now), CheckpointVisualStatus.inactive);
      expect(
        collectiveCheckpointStatusLabel(CheckpointVisualStatus.verified, role: SiteRole.officer, verifiedInCurrentRound: true, verifiedByCurrentUser: false),
        'Selesai oleh rekan',
      );
      expect(
        collectiveCheckpointStatusLabel(CheckpointVisualStatus.verified, role: SiteRole.officer, verifiedInCurrentRound: true, verifiedByCurrentUser: true),
        'Selesai',
      );
    });

    test('buildCheckpointPosterPdfBytes generates valid PDF bytes', () async {
      final site = _sampleSite();
      final cp = _sampleCheckpoint();
      final payload = CheckpointQrPayload(
        checkpointId: cp.id,
        siteId: site.id,
        code: cp.code,
        name: cp.name,
        qrTokenVersion: 1,
        qrPayload: 'RD1|${site.id}|${cp.id}|1|${'b' * 64}',
      );
      final bytes = await buildCheckpointPosterPdfBytes(site: site, checkpoint: cp, payload: payload);
      expect(bytes.length, greaterThan(500));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('Progressive V3 PatrolMapScreen across all 4 states', () {
    testWidgets('Unregistered Resident sees <= 1km general active-site markers without checkpoint leak', (tester) async {
      await setViewport(tester, width: 390, height: 844);
      final reading = LocationReading(
        latitude: -7.28251,
        longitude: 112.79548,
        accuracyMeters: 15,
        isMocked: false,
        capturedAtUtc: DateTime.utc(2026, 11, 29, 15, 0),
        monotonicMs: 1000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(reading)),
            nearbyActiveSitesProvider((latitude: reading.latitude, longitude: reading.longitude, radiusMeters: 1000))
                .overrideWith(
                  (ref) async => const <NearbySiteSummary>[
                    NearbySiteSummary(
                      id: _siteId,
                      name: 'Perumahan Taman Surya',
                      siteType: SiteType.perumahan,
                      centerLat: -7.28251,
                      centerLng: 112.79548,
                      defaultGeofenceMeters: 30,
                      distanceMeters: 250,
                    ),
                  ],
                ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const Scaffold(body: PatrolMapScreen())),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('1 Wilayah Aktif (<= 1 km)'), findsOneWidget);
      expect(find.text('Pindai QR & Ambil Foto'), findsNothing);
      expect(find.text('Tambah Pos Patroli'), findsNothing);
    });

    testWidgets('Active Resident sees aggregate round progress + own Rumah Saya pin without checkpoint leak', (tester) async {
      await setViewport(tester, width: 390, height: 844);
      final cp1 = _sampleCheckpoint();
      final cp2 = _sampleCheckpoint(
        id: '33333333-3333-3333-3333-333333333333',
        code: 'POS-02',
        name: 'Pos Taman Belakang',
        lat: -7.28300,
        lng: 112.79600,
      );
      final repo = FakeCheckpointRepository(
        initialCheckpoints: [cp1, cp2],
        initialSummary: [
          CheckpointPatrolSummary(checkpointId: cp1.id, verifiedCount: 2, lastVerifiedAt: DateTime.utc(2026, 11, 29, 14, 0)),
        ],
      );
      addTearDown(repo.dispose);
      final ownWatch = _sampleEmptyHouse(residentId: 'user-resident');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkpointRepositoryProvider.overrideWithValue(repo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(null)),
            pendingOfflineCountProvider(_siteId).overrideWith((ref) => Stream<int>.value(0)),
            activeSosEventsProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            emptyHouseWatchesProvider(_siteId).overrideWith((ref) => Stream.value([ownWatch])),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: PatrolMapScreen(activeMembership: _membershipFor(SiteRole.resident))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('1/2 Pos Terverifikasi'), findsOneWidget);
      expect(find.textContaining('Ringkasan Ronde'), findsOneWidget);
      expect(find.textContaining('1 dari 2 titik patroli terpantau aman'), findsOneWidget);
      expect(find.text('Rumah Saya Dipantau: Blok C No. 12'), findsOneWidget);
      expect(find.byIcon(Icons.cottage_outlined), findsWidgets);
      // Zero checkpoint pin or Staff empty-house pin leaked to Resident.
      expect(find.text('Pos Gerbang Utama'), findsNothing);
      expect(find.byIcon(Icons.home_work_outlined), findsNothing);
      expect(find.text('Pindai QR & Ambil Foto'), findsNothing);
    });

    testWidgets('Officer sees live GPS, collective status, purple Rumah Kosong priority pin, and 1-tap Scan CTA', (tester) async {
      await setViewport(tester, width: 390, height: 844);
      final cp = _sampleCheckpoint();
      final repo = FakeCheckpointRepository(initialCheckpoints: [cp]);
      addTearDown(repo.dispose);
      Checkpoint? startedCheckinFor;
      final watch = _sampleEmptyHouse(residentId: 'warga-99');

      final officerMembership = _membershipFor(SiteRole.officer);
      final nowUtc = DateTime.utc(2026, 11, 29, 15, 0);
      final activeShift = PatrolSchedule(
        id: 'sch-map-active',
        siteId: _siteId,
        officerId: officerMembership.membership.userId,
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 11, 29),
        startsAt: nowUtc.subtract(const Duration(hours: 1)),
        endsAt: nowUtc.add(const Duration(hours: 7)),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 11, 28),
      );

      final reading = LocationReading(
        latitude: -7.28255,
        longitude: 112.79550,
        accuracyMeters: 12.0,
        isMocked: false,
        capturedAtUtc: nowUtc,
        monotonicMs: 1000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(siteId: _siteId, year: nowUtc.year, month: nowUtc.month),
            ).overrideWith((ref) => Stream.value([activeShift])),
            checkpointRepositoryProvider.overrideWithValue(repo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(reading)),
            pendingOfflineCountProvider(_siteId).overrideWith((ref) => Stream<int>.value(0)),
            activeSosEventsProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            emptyHouseWatchesProvider(_siteId).overrideWith((ref) => Stream.value([watch])),
            mapShiftCheckinsProvider(_siteId).overrideWith((ref) => Stream<List<PatrolCheckin>>.value(const [])),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: PatrolMapScreen(
                activeMembership: officerMembership,
                onStartOfficerCheckin: (selected) => startedCheckinFor = selected,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('GPS 12 m'), findsOneWidget);
      expect(find.text('Tambah Pos Patroli'), findsNothing);
      expect(find.text('Prioritas Rumah Kosong (1)'), findsOneWidget);
      expect(find.byIcon(Icons.home_work_outlined), findsWidgets);
      expect(find.text('Pindai QR & Ambil Foto'), findsOneWidget);

      await tester.tap(find.text('Pos Gerbang Utama'));
      await tester.pumpAndSettle();
      expect(find.text('Cetak / Ekspor Poster QR'), findsNothing);
      expect(find.textContaining('Dalam Radius'), findsOneWidget);

      await tester.tap(find.text('Pindai QR & Ambil Foto').last);
      await tester.pumpAndSettle();
      expect(startedCheckinFor?.id, cp.id);
    });

    testWidgets('Admin Hybrid CRUD creates pos without Target Jam, exports static QR PDF, regenerates QR in emergency, and deactivates', (tester) async {
      await setViewport(tester, width: 412, height: 915);
      final repo = FakeCheckpointRepository();
      final exporter = FakeQrPosterExporter();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkpointRepositoryProvider.overrideWithValue(repo),
            qrPosterExporterProvider.overrideWithValue(exporter),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(null)),
            pendingOfflineCountProvider(_siteId).overrideWith((ref) => Stream<int>.value(0)),
            activeSosEventsProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            emptyHouseWatchesProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            mapShiftCheckinsProvider(_siteId).overrideWith((ref) => Stream<List<PatrolCheckin>>.value(const [])),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: PatrolMapScreen(activeMembership: _membershipFor(SiteRole.admin))),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada titik patroli'), findsOneWidget);
      await tester.tap(find.text('Tambah Pos Patroli').last);
      await tester.pumpAndSettle();

      // V3 Hybrid Pos CRUD removes fixed Target Jam and exposes Pakai Lokasi Saya.
      expect(find.text('Pakai Lokasi Saya'), findsOneWidget);
      expect(find.textContaining('Target Jam'), findsNothing);

      await tester.enterText(find.widgetWithText(TextFormField, 'Nama Pos Patroli'), 'Pos Gerbang Selatan');
      await tester.ensureVisible(find.text('Simpan Pos Baru'));
      await tester.tap(find.text('Simpan Pos Baru'));
      await tester.pumpAndSettle();

      expect(repo.createCalls, 1);
      expect(repo.lastCreated?.targetTimeLocal, isNull);
      expect(find.text('Pos Gerbang Selatan'), findsOneWidget);

      await tester.tap(find.text('Pos Gerbang Selatan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cetak / Ekspor Poster QR'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('Perumahan Taman Surya'), findsOneWidget);
      expect(find.textContaining('Stiker Statis v1'), findsOneWidget);

      await tester.ensureVisible(find.text('Cetak Ulang / Ekspor PDF'));
      await tester.tap(find.text('Cetak Ulang / Ekspor PDF'));
      await tester.pumpAndSettle();
      expect(exporter.pdfShareCalls, 1);

      await tester.ensureVisible(find.text('Buat Ulang Kode QR Baru'));
      await tester.tap(find.text('Buat Ulang Kode QR Baru'));
      await tester.pumpAndSettle();
      expect(find.text('Buat Ulang Kode QR Baru?'), findsOneWidget);

      await tester.tap(find.text('Cabut & Buat Baru'));
      await tester.pumpAndSettle();
      expect(repo.regenerateCalls, 1);
      expect(find.textContaining('Stiker Statis v2'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pos Gerbang Selatan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nonaktifkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.deactivateCalls, 1);
    });

    testWidgets('Officer map distinguishes self (Selesai) vs peer (Selesai oleh rekan) and locks check-in CTAs when off-duty or shift completed', (tester) async {
      await setViewport(tester, width: 390, height: 844);
      final nowUtc = DateTime.utc(2026, 11, 29, 18, 15);
      final officerMembership = _membershipFor(SiteRole.officer);
      final cp1 = _sampleCheckpoint(id: 'cp-self', code: 'POS-01', name: 'Pos Sendiri');
      final cp2 = _sampleCheckpoint(id: 'cp-peer', code: 'POS-02', name: 'Pos Rekan', lat: -7.28270, lng: 112.79570);
      final watch = _sampleEmptyHouse(residentId: 'warga-99');
      final repo = FakeCheckpointRepository(initialCheckpoints: [cp1, cp2]);
      addTearDown(repo.dispose);

      final completedShift = PatrolSchedule(
        id: 'sch-done',
        siteId: _siteId,
        officerId: officerMembership.membership.userId,
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 11, 29),
        startsAt: nowUtc.subtract(const Duration(hours: 2)),
        endsAt: nowUtc.add(const Duration(hours: 6)),
        status: ScheduleStatus.completed,
        createdAt: DateTime.utc(2026, 11, 28),
        updatedAt: nowUtc.subtract(const Duration(minutes: 5)),
      );
      final selfCheckin = PatrolCheckin(
        id: 'chk-self',
        clientEventId: 'evt-self',
        siteId: _siteId,
        checkpointId: 'cp-self',
        officerId: officerMembership.membership.userId,
        qrTokenVersionScanned: 1,
        photoPath: '$_siteId/checkins/self.jpg',
        photoSha256: 'a' * 64,
        capturedAtClient: nowUtc.subtract(const Duration(minutes: 10)),
        syncedAtServer: nowUtc.subtract(const Duration(minutes: 10)),
        latitude: -7.28251,
        longitude: 112.79548,
        accuracyMeters: 10,
        distanceMeters: 2,
        isMocked: false,
        isOfflineSubmission: false,
        officerNote: '',
        autoStatus: AutoVerificationStatus.autoVerified,
        flagReasons: const [],
        effectiveStatus: EffectiveCheckinStatus.autoVerified,
        createdAt: nowUtc.subtract(const Duration(minutes: 10)),
      );
      final peerCheckin = PatrolCheckin(
        id: 'chk-peer',
        clientEventId: 'evt-peer',
        siteId: _siteId,
        checkpointId: 'cp-peer',
        officerId: 'other-officer',
        qrTokenVersionScanned: 1,
        photoPath: '$_siteId/checkins/peer.jpg',
        photoSha256: 'b' * 64,
        capturedAtClient: nowUtc.subtract(const Duration(minutes: 8)),
        syncedAtServer: nowUtc.subtract(const Duration(minutes: 8)),
        latitude: -7.28270,
        longitude: 112.79570,
        accuracyMeters: 10,
        distanceMeters: 2,
        isMocked: false,
        isOfflineSubmission: false,
        officerNote: '',
        autoStatus: AutoVerificationStatus.autoVerified,
        flagReasons: const [],
        effectiveStatus: EffectiveCheckinStatus.autoVerified,
        createdAt: nowUtc.subtract(const Duration(minutes: 8)),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(siteId: _siteId, year: nowUtc.year, month: nowUtc.month),
            ).overrideWith((ref) => Stream.value([completedShift])),
            checkpointRepositoryProvider.overrideWithValue(repo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(null)),
            pendingOfflineCountProvider(_siteId).overrideWith((ref) => Stream<int>.value(1)),
            activeSosEventsProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            emptyHouseWatchesProvider(_siteId).overrideWith((ref) => Stream.value([watch])),
            mapShiftCheckinsProvider(_siteId).overrideWith((ref) => Stream.value([selfCheckin, peerCheckin])),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: PatrolMapScreen(activeMembership: officerMembership)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Self checkpoint shows 'Selesai', peer shows 'Selesai oleh rekan', floating scan CTA is hidden, offline bar stays visible.
      expect(find.text('Selesai'), findsOneWidget);
      expect(find.text('Selesai oleh rekan'), findsOneWidget);
      expect(find.text('Pindai QR & Ambil Foto'), findsNothing);
      expect(find.text('1 Tersimpan Tanpa Sinyal'), findsOneWidget);

      // Opening CheckpointDetailSheet for self checkpoint shows 'Selesai' and read-only lock notice (no scan CTA).
      await tester.tap(find.text('Pos Sendiri'));
      await tester.pumpAndSettle();
      expect(find.text('Pindai QR & Ambil Foto'), findsNothing);
      expect(find.textContaining('diselesaikan pengurus'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup detail pos'));
      await tester.pumpAndSettle();

      // Opening EmptyHousePrioritySheet hides photo check-in button and shows lock notice.
      await tester.scrollUntilVisible(
        find.text('Blok C No. 12'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Blok C No. 12'));
      await tester.pumpAndSettle();
      expect(find.text('Ambil Foto Pemeriksaan Rumah'), findsNothing);
      expect(find.textContaining('diselesaikan pengurus'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
