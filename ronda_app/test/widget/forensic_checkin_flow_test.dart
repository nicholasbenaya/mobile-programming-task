import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/checkin_repository.dart';
import 'package:ronda_app/domain/repositories/checkpoint_repository.dart';
import 'package:ronda_app/domain/services/qr_codec.dart';
import 'package:ronda_app/presentation/checkin/checkin_confirm_sheet.dart';
import 'package:ronda_app/presentation/checkin/forensic_camera_screen.dart';
import 'package:ronda_app/presentation/checkin/qr_scan_screen.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

class _FakeForensicPhotoService extends ForensicPhotoService {
  _FakeForensicPhotoService({this.photoToReturn});

  ProcessedForensicPhoto? photoToReturn;
  int captureCalls = 0;

  @override
  Future<ProcessedForensicPhoto?> captureLivePhotoAndProcess({required String clientEventId}) async {
    captureCalls++;
    return photoToReturn;
  }
}

class _FakeCheckinRepository implements CheckinRepository {
  _FakeCheckinRepository({this.simulateOffline = false});

  bool simulateOffline;
  final List<CheckinSubmissionDraft> submittedDrafts = <CheckinSubmissionDraft>[];
  final List<OfflineQueueItem> _queue = <OfflineQueueItem>[];
  final _pendingCountController = StreamController<int>.broadcast();
  int syncNowCalls = 0;

  void dispose() => _pendingCountController.close();

  @override
  Future<CheckinSubmitOutcome> submitCheckin(CheckinSubmissionDraft draft) async {
    submittedDrafts.add(draft);
    if (simulateOffline) {
      final queued = OfflineQueueItem(
        clientEventId: draft.clientEventId,
        siteId: draft.siteId,
        checkpointId: draft.checkpointId,
        localPhotoPath: draft.localPhotoPath,
        photoSha256: draft.photoSha256,
        capturedAtClient: draft.capturedAtClient,
        syncState: OfflineSyncState.pending,
        retryCount: 0,
        checkpointName: 'Pos Gerbang Utama',
      );
      _queue.add(queued);
      _pendingCountController.add(_queue.length);
      return CheckinSubmitOutcome(queuedItem: queued);
    }

    final checkin = PatrolCheckin(
      id: 'chk-1',
      clientEventId: draft.clientEventId,
      siteId: draft.siteId,
      checkpointId: draft.checkpointId,
      officerId: 'officer-1',
      qrTokenVersionScanned: draft.isQrDamagedBypass ? 0 : 1,
      photoPath: '${draft.siteId}/checkins/officer-1/${draft.clientEventId}.jpg',
      photoSha256: draft.photoSha256,
      capturedAtClient: draft.capturedAtClient,
      syncedAtServer: draft.capturedAtClient,
      latitude: draft.latitude,
      longitude: draft.longitude,
      accuracyMeters: draft.accuracyMeters,
      distanceMeters: 4.5,
      isMocked: draft.isMocked,
      isOfflineSubmission: false,
      officerNote: draft.officerNote,
      autoStatus: draft.isQrDamagedBypass ? AutoVerificationStatus.flaggedReview : AutoVerificationStatus.autoVerified,
      flagReasons: draft.isQrDamagedBypass
          ? const <CheckinFlagReason>[CheckinFlagReason.qrBypassedDamaged]
          : const <CheckinFlagReason>[],
      effectiveStatus: draft.isQrDamagedBypass
          ? EffectiveCheckinStatus.flaggedReview
          : EffectiveCheckinStatus.autoVerified,
      createdAt: draft.capturedAtClient,
    );
    return CheckinSubmitOutcome(syncedCheckin: checkin);
  }

  @override
  Stream<int> watchPendingOfflineCount(String siteId) async* {
    yield _queue.where((item) => item.siteId == siteId).length;
    yield* _pendingCountController.stream;
  }

  @override
  Future<List<OfflineQueueItem>> fetchPendingOfflineItems(String siteId) async =>
      _queue.where((item) => item.siteId == siteId).toList(growable: false);

  @override
  Future<SyncRunSummary> syncNow() async {
    syncNowCalls++;
    final synced = _queue.length;
    _queue.clear();
    _pendingCountController.add(0);
    return SyncRunSummary(syncedCount: synced, failedCount: 0, remainingCount: 0);
  }

  @override
  Stream<List<PatrolCheckin>> watchShiftCheckins({required String siteId, DateTime? since, String? officerId}) =>
      Stream.value(const <PatrolCheckin>[]);

  @override
  Future<List<PatrolCheckin>> fetchAuditQueue({required String siteId, AuditQueueFilter filter = const AuditQueueFilter()}) async =>
      const <PatrolCheckin>[];

  @override
  Future<String> getEvidenceSignedUrl(String storagePath, {Duration expiresIn = const Duration(minutes: 15)}) async =>
      'https://example.invalid/signed.jpg';

  @override
  Future<PatrolCheckin> reviewCheckinManual({
    required String checkinId,
    required ManualReviewStatus decision,
    required String reviewNote,
  }) => throw UnimplementedError();

  @override
  Future<List<CheckinAuditLog>> fetchCheckinAuditLogs(String checkinId) async => const <CheckinAuditLog>[];

  @override
  Future<List<PatrolCheckin>> fetchEmptyHouseCheckins(String emptyHouseWatchId) async => const <PatrolCheckin>[];
}

class _StubCheckpointRepository implements CheckpointRepository {
  _StubCheckpointRepository(this._checkpoints);

  final List<Checkpoint> _checkpoints;

  @override
  Stream<List<Checkpoint>> watchCheckpoints(String siteId, {bool activeOnly = false}) => Stream.value(_checkpoints);

  @override
  Future<List<CheckpointPatrolSummary>> fetchPatrolSummary({required String siteId, DateTime? since}) async =>
      const <CheckpointPatrolSummary>[];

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
  }) => throw UnimplementedError();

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
  }) => throw UnimplementedError();

  @override
  Future<void> deactivateCheckpoint(String checkpointId) => throw UnimplementedError();

  @override
  Future<CheckpointQrPayload> getAdminQrPayload(String checkpointId) => throw UnimplementedError();

  @override
  Future<CheckpointQrPayload> regenerateQrToken(String checkpointId) => throw UnimplementedError();
}

const String _siteId = '11111111-1111-1111-1111-111111111111';
const String _checkpointId = '22222222-2222-2222-2222-222222222222';
final String _validQrPayload = QrCodec.encode(
  siteId: _siteId,
  checkpointId: _checkpointId,
  tokenVersion: 1,
  secret: '0123456789abcdef0123456789abcdef',
);

Site _site() => Site(
  id: _siteId,
  name: 'Perumahan Cendana',
  siteType: SiteType.perumahan,
  addressSummary: 'Surabaya Timur',
  inviteCode: 'CENDANA1',
  requireJoinApproval: true,
  centerLat: -7.28251,
  centerLng: 112.79548,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 3,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 1, 1),
);

Checkpoint _checkpoint() => Checkpoint(
  id: _checkpointId,
  siteId: _siteId,
  code: 'POS-01',
  name: 'Pos Gerbang Utama',
  description: 'Pos jaga depan',
  latitude: -7.28251,
  longitude: 112.79548,
  radiusMeters: 30,
  sortOrder: 0,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 1, 1),
);

SiteMembershipWithSite _officerMembership() => SiteMembershipWithSite(
  membership: SiteMembership(
    id: 'mem-officer',
    siteId: _siteId,
    userId: 'officer-1',
    role: SiteRole.officer,
    status: MembershipStatus.active,
    unitAddress: '',
    joinedAt: DateTime.utc(2026, 1, 1),
  ),
  site: _site(),
);

void main() {
  Future<void> setPhoneViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('3-step V3 Officer Forensic & QR-Damaged Check-In flow', () {
    testWidgets('completes QR scan -> Dual-GPS Camera HUD -> confirm -> Antrean Tanpa Sinyal + sync', (tester) async {
      await setPhoneViewport(tester);
      final cp = _checkpoint();
      final checkinRepo = _FakeCheckinRepository(simulateOffline: true);
      addTearDown(checkinRepo.dispose);

      final nowUtc = DateTime.now().toUtc();
      final officerMembership = _officerMembership();
      final activeShift = PatrolSchedule(
        id: 'sch-active-1',
        siteId: _siteId,
        officerId: officerMembership.membership.userId,
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day),
        startsAt: nowUtc.subtract(const Duration(hours: 2)),
        endsAt: nowUtc.add(const Duration(hours: 6)),
        status: ScheduleStatus.scheduled,
        createdAt: nowUtc.subtract(const Duration(days: 1)),
      );
      final fakePhoto = ProcessedForensicPhoto(
        localFilePath: 'nonexistent_test_photo.jpg',
        sha256Hex: 'a3f9c1209b4e8d71c6f20a145d3c8e7f9012a4b6c8d0e2f4a6b8c0d2e4f68b4d',
        sizeBytes: 245760,
        capturedAtUtc: nowUtc,
        monotonicMs: 4200,
      );
      final photoService = _FakeForensicPhotoService(photoToReturn: fakePhoto);
      final reading = LocationReading(
        latitude: -7.28254,
        longitude: 112.79550,
        accuracyMeters: 12.0,
        isMocked: false,
        capturedAtUtc: nowUtc,
        monotonicMs: 4200,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(siteId: _siteId, year: nowUtc.year, month: nowUtc.month),
            ).overrideWith((ref) => Stream.value([activeShift])),
            checkpointRepositoryProvider.overrideWithValue(_StubCheckpointRepository([cp])),
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            forensicPhotoServiceProvider.overrideWithValue(photoService),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            isOnlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(reading)),
            activeSosEventsProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            emptyHouseWatchesProvider(_siteId).overrideWith((ref) => Stream.value(const [])),
            mapShiftCheckinsProvider(_siteId).overrideWith((ref) => Stream<List<PatrolCheckin>>.value(const [])),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: PatrolMapScreen(
                activeMembership: officerMembership,
                qrScannerBuilder: (context, onDetected, torchOn) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(torchOn ? 'Senter Aktif' : 'Senter Mati'),
                      FilledButton(onPressed: () => onDetected('INVALID-QR'), child: const Text('Simulasi QR Salah')),
                      FilledButton(onPressed: () => onDetected(_validQrPayload), child: const Text('Simulasi QR Valid')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pindai QR & Ambil Foto'));
      await tester.pumpAndSettle();
      expect(find.byType(QrScanScreen), findsOneWidget);
      expect(find.textContaining('Dalam Radius POS-01'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.flash_off_rounded));
      await tester.pump();
      expect(find.text('Senter Aktif'), findsOneWidget);

      await tester.tap(find.text('Simulasi QR Salah'));
      await tester.pump();
      expect(find.textContaining('Format stiker QR tidak dikenali'), findsOneWidget);

      await tester.tap(find.text('Simulasi QR Valid'));
      await tester.pumpAndSettle();
      expect(find.byType(ForensicCameraScreen), findsOneWidget);
      expect(find.text('Ambil Foto Langsung (Kamera)'), findsOneWidget);
      expect(find.textContaining('Galeri'), findsNothing);
      expect(find.text('Tanpa Sinyal'), findsOneWidget);

      await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();
      expect(photoService.captureCalls, 1);
      expect(find.text('Siap Terverifikasi'), findsOneWidget);
      expect(find.text(formatForensicWibTime(nowUtc)), findsOneWidget);
      expect(find.text('a3f9c120...f68b4d'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Gerbang terkunci rapat');
      await tester.ensureVisible(find.text('Simpan ke Antrean Tanpa Sinyal'));
      await tester.tap(find.text('Simpan ke Antrean Tanpa Sinyal'));
      await tester.pumpAndSettle();

      expect(checkinRepo.submittedDrafts, hasLength(1));
      expect(checkinRepo.submittedDrafts.first.scheduleId, 'sch-active-1');
      expect(checkinRepo.submittedDrafts.first.officerNote, 'Gerbang terkunci rapat');
      expect(checkinRepo.submittedDrafts.first.isQrDamagedBypass, isFalse);

      expect(find.text('1 Tersimpan Tanpa Sinyal'), findsOneWidget);

      await tester.tap(find.text('Buka Antrean'));
      await tester.pumpAndSettle();
      expect(find.text('Antrean Tanpa Sinyal'), findsOneWidget);
      expect(find.textContaining('Diambil pukul'), findsWidgets);

      await tester.tap(find.text('Sinkronkan Semua Sekarang'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(checkinRepo.syncNowCalls, 1);
      expect(find.textContaining('Sinkronisasi selesai: 1 berhasil dikirim, 0 tersisa.'), findsOneWidget);
    });

    testWidgets('in-radius Laporkan Stiker QR Rusak / Hilang bypass submits isQrDamagedBypass == true', (tester) async {
      await setPhoneViewport(tester);
      final cp = _checkpoint();
      final checkinRepo = _FakeCheckinRepository(simulateOffline: false);
      addTearDown(checkinRepo.dispose);

      final nowUtc = DateTime.now().toUtc();
      final fakePhoto = ProcessedForensicPhoto(
        localFilePath: 'nonexistent_damaged_qr.jpg',
        sha256Hex: 'b4e8d71c6f20a145d3c8e7f9012a4b6c8d0e2f4a6b8c0d2e4f68b4da3f9c1209',
        sizeBytes: 198400,
        capturedAtUtc: nowUtc,
        monotonicMs: 5100,
      );
      final photoService = _FakeForensicPhotoService(photoToReturn: fakePhoto);
      final inRadiusReading = LocationReading(
        latitude: -7.28252,
        longitude: 112.79549,
        accuracyMeters: 10.0,
        isMocked: false,
        capturedAtUtc: nowUtc,
        monotonicMs: 5000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            forensicPhotoServiceProvider.overrideWithValue(photoService),
            isOnlineProvider.overrideWith((ref) => Stream<bool>.value(true)),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(inRadiusReading)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: QrScanScreen(
              site: _site(),
              checkpoints: [cp],
              scannerBuilder: (_, _, _) => const Center(child: Text('Kamera QR')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Dalam Radius POS-01'), findsOneWidget);
      await tester.tap(find.text('Laporkan Stiker QR Rusak / Hilang'));
      await tester.pumpAndSettle();

      expect(find.byType(ForensicCameraScreen), findsOneWidget);
      expect(find.textContaining('Stiker QR Rusak · Wajib Foto Kondisi Pos'), findsOneWidget);

      await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Stiker QR terkelupas hujan');
      await tester.ensureVisible(find.text('Kirim Check-In'));
      await tester.tap(find.text('Kirim Check-In'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(checkinRepo.submittedDrafts, hasLength(1));
      expect(checkinRepo.submittedDrafts.first.isQrDamagedBypass, isTrue);
      expect(checkinRepo.submittedDrafts.first.qrRawPayload, isEmpty);
      expect(checkinRepo.submittedDrafts.first.officerNote, 'Stiker QR terkelupas hujan');
    });

    testWidgets('cannot bypass live photo capture when officer cancels camera', (tester) async {
      await setPhoneViewport(tester);
      final photoService = _FakeForensicPhotoService(photoToReturn: null);
      final checkinRepo = _FakeCheckinRepository();
      addTearDown(checkinRepo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            forensicPhotoServiceProvider.overrideWithValue(photoService),
            isOnlineProvider.overrideWith((ref) => Stream<bool>.value(true)),
            liveLocationProvider.overrideWith((ref) => Stream<LocationReading?>.value(null)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ForensicCameraScreen(site: _site(), checkpoint: _checkpoint(), qrRawPayload: _validQrPayload),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(checkinRepo.submittedDrafts, isEmpty);
      expect(find.text('Kirim Check-In'), findsNothing);
      expect(find.textContaining('Foto langsung dari kamera wajib diambil'), findsOneWidget);
    });

    testWidgets('mid-flow CheckinConfirmSheet guard aborts submit and shows SnackBar if shift closes before submit', (tester) async {
      await setPhoneViewport(tester);
      final nowUtc = DateTime.utc(2026, 4, 21, 18, 20);
      final officerMembership = _officerMembership();
      final checkinRepo = _FakeCheckinRepository();
      addTearDown(checkinRepo.dispose);

      final schedulesCtrl = StreamController<List<PatrolSchedule>>.broadcast();
      addTearDown(schedulesCtrl.close);
      final activeShift = PatrolSchedule(
        id: 'sch-midflow',
        siteId: _siteId,
        officerId: officerMembership.membership.userId,
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 4, 21),
        startsAt: nowUtc.subtract(const Duration(hours: 2)),
        endsAt: nowUtc.add(const Duration(hours: 6)),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
      );
      final fakePhoto = ProcessedForensicPhoto(
        localFilePath: 'nonexistent_midflow.jpg',
        sha256Hex: 'a3f9c1209b4e8d71c6f20a145d3c8e7f9012a4b6c8d0e2f4a6b8c0d2e4f68b4d',
        sizeBytes: 180000,
        capturedAtUtc: nowUtc,
        monotonicMs: 5100,
      );
      final reading = LocationReading(
        latitude: -7.28251,
        longitude: 112.79548,
        accuracyMeters: 8.0,
        isMocked: false,
        capturedAtUtc: nowUtc,
        monotonicMs: 5100,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(siteId: _siteId, year: nowUtc.year, month: nowUtc.month),
            ).overrideWith((ref) async* {
              yield [activeShift];
              yield* schedulesCtrl.stream;
            }),
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            isOnlineProvider.overrideWith((ref) => Stream<bool>.value(true)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: CheckinConfirmSheet(
                site: _site(),
                checkpoint: _checkpoint(),
                clientEventId: 'evt-midflow-1',
                qrRawPayload: _validQrPayload,
                photo: fakePhoto,
                location: reading,
                activeSchedule: activeShift,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Admin marks the shift completed while Officer is reviewing CheckinConfirmSheet.
      schedulesCtrl.add([
        activeShift.copyWith(
          status: ScheduleStatus.completed,
          updatedAt: nowUtc,
        ),
      ]);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Kirim Check-In'));
      await tester.tap(find.text('Kirim Check-In'));
      await tester.pumpAndSettle();

      expect(checkinRepo.submittedDrafts, isEmpty);
      expect(
        find.textContaining('Shift jaga Anda telah diselesaikan pengurus'),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
