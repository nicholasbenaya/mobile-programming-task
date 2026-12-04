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
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/checkin_repository.dart';
import 'package:ronda_app/domain/repositories/checkpoint_repository.dart';
import 'package:ronda_app/domain/services/qr_codec.dart';
import 'package:ronda_app/presentation/checkin/forensic_camera_screen.dart';
import 'package:ronda_app/presentation/checkin/qr_scan_screen.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

class _FakeForensicPhotoService extends ForensicPhotoService {
  _FakeForensicPhotoService({this.photoToReturn});

  ProcessedForensicPhoto? photoToReturn;
  int captureCalls = 0;

  @override
  Future<ProcessedForensicPhoto?> captureLivePhotoAndProcess({
    required String clientEventId,
  }) async {
    captureCalls++;
    return photoToReturn;
  }
}

class _FakeCheckinRepository implements CheckinRepository {
  _FakeCheckinRepository({this.simulateOffline = false});

  bool simulateOffline;
  final List<CheckinSubmissionDraft> submittedDrafts =
      <CheckinSubmissionDraft>[];
  final List<OfflineQueueItem> _queue = <OfflineQueueItem>[];
  final _pendingCountController = StreamController<int>.broadcast();
  int syncNowCalls = 0;

  void dispose() {
    _pendingCountController.close();
  }

  void seedPendingItem(OfflineQueueItem item) {
    _queue.add(item);
    _pendingCountController.add(_queue.length);
  }

  @override
  Future<CheckinSubmitOutcome> submitCheckin(
    CheckinSubmissionDraft draft,
  ) async {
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
      qrTokenVersionScanned: 1,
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
      autoStatus: AutoVerificationStatus.autoVerified,
      flagReasons: const <CheckinFlagReason>[],
      effectiveStatus: EffectiveCheckinStatus.autoVerified,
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
  Future<List<OfflineQueueItem>> fetchPendingOfflineItems(String siteId) async {
    return _queue
        .where((item) => item.siteId == siteId)
        .toList(growable: false);
  }

  @override
  Future<SyncRunSummary> syncNow() async {
    syncNowCalls++;
    final synced = _queue.length;
    _queue.clear();
    _pendingCountController.add(0);
    return SyncRunSummary(
      syncedCount: synced,
      failedCount: 0,
      remainingCount: 0,
    );
  }

  @override
  Stream<List<PatrolCheckin>> watchShiftCheckins({
    required String siteId,
    DateTime? since,
    String? officerId,
  }) => Stream.value(const <PatrolCheckin>[]);

  @override
  Future<List<PatrolCheckin>> fetchAuditQueue({
    required String siteId,
    AuditQueueFilter filter = const AuditQueueFilter(),
  }) async => const <PatrolCheckin>[];

  @override
  Future<String> getEvidenceSignedUrl(
    String storagePath, {
    Duration expiresIn = const Duration(minutes: 15),
  }) async => 'https://example.invalid/signed.jpg';

  @override
  Future<PatrolCheckin> reviewCheckinManual({
    required String checkinId,
    required ManualReviewStatus decision,
    required String reviewNote,
  }) => throw UnimplementedError();

  @override
  Future<List<CheckinAuditLog>> fetchCheckinAuditLogs(String checkinId) async =>
      const <CheckinAuditLog>[];

  @override
  Future<List<PatrolCheckin>> fetchEmptyHouseCheckins(
    String emptyHouseWatchId,
  ) async => const <PatrolCheckin>[];
}

class _StubCheckpointRepository implements CheckpointRepository {
  _StubCheckpointRepository(this._checkpoints);

  final List<Checkpoint> _checkpoints;

  @override
  Stream<List<Checkpoint>> watchCheckpoints(
    String siteId, {
    bool activeOnly = false,
  }) => Stream.value(_checkpoints);

  @override
  Future<List<CheckpointPatrolSummary>> fetchPatrolSummary({
    required String siteId,
    DateTime? since,
  }) async => const <CheckpointPatrolSummary>[];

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
  Future<void> deactivateCheckpoint(String checkpointId) =>
      throw UnimplementedError();

  @override
  Future<CheckpointQrPayload> getAdminQrPayload(String checkpointId) =>
      throw UnimplementedError();

  @override
  Future<CheckpointQrPayload> regenerateQrToken(String checkpointId) =>
      throw UnimplementedError();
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

  group('3-step Officer Forensic Check-In flow', () {
    testWidgets(
      'completes QR scan -> mandatory live camera -> forensic confirmation -> offline queue + manual sync',
      (tester) async {
        await setPhoneViewport(tester);
        final cp = _checkpoint();
        final checkinRepo = _FakeCheckinRepository(simulateOffline: true);
        addTearDown(checkinRepo.dispose);

        final fakePhoto = ProcessedForensicPhoto(
          localFilePath: 'nonexistent_test_photo.jpg',
          sha256Hex:
              'a3f9c1209b4e8d71c6f20a145d3c8e7f9012a4b6c8d0e2f4a6b8c0d2e4f68b4d',
          sizeBytes: 245760,
          capturedAtUtc: DateTime.utc(2026, 11, 29, 15, 34, 9),
          monotonicMs: 4200,
        );
        final photoService = _FakeForensicPhotoService(
          photoToReturn: fakePhoto,
        );
        final reading = LocationReading(
          latitude: -7.28254,
          longitude: 112.79550,
          accuracyMeters: 12.0,
          isMocked: false,
          capturedAtUtc: DateTime.utc(2026, 11, 29, 15, 34, 9),
          monotonicMs: 4200,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              checkpointRepositoryProvider.overrideWithValue(
                _StubCheckpointRepository([cp]),
              ),
              checkinRepositoryProvider.overrideWithValue(checkinRepo),
              forensicPhotoServiceProvider.overrideWithValue(photoService),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              isOnlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
              liveLocationProvider.overrideWith(
                (ref) => Stream<LocationReading?>.value(reading),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: PatrolMapScreen(
                  activeMembership: _officerMembership(),
                  qrScannerBuilder: (context, onDetected, torchOn) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(torchOn ? 'Senter Aktif' : 'Senter Mati'),
                        FilledButton(
                          onPressed: () => onDetected('INVALID-QR'),
                          child: const Text('Simulasi QR Salah'),
                        ),
                        FilledButton(
                          onPressed: () => onDetected(_validQrPayload),
                          child: const Text('Simulasi QR Valid'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Launch Step 1 from Officer map CTA.
        await tester.tap(find.text('Scan Pos Patroli'));
        await tester.pumpAndSettle();
        expect(find.byType(QrScanScreen), findsOneWidget);

        // Toggle torch and verify invalid QR shows clear error.
        await tester.tap(find.byIcon(Icons.flash_off_rounded));
        await tester.pump();
        expect(find.text('Senter Aktif'), findsOneWidget);

        await tester.tap(find.text('Simulasi QR Salah'));
        await tester.pump();
        expect(
          find.textContaining('Format stiker QR tidak dikenali'),
          findsOneWidget,
        );

        // Scan valid QR -> enters Step 2 (ForensicCameraScreen).
        await tester.tap(find.text('Simulasi QR Valid'));
        await tester.pumpAndSettle();
        expect(find.byType(ForensicCameraScreen), findsOneWidget);
        expect(find.text('Ambil Foto Langsung (Kamera)'), findsOneWidget);
        expect(find.textContaining('Galeri'), findsNothing);
        expect(find.text('Offline (Antrean Lokal)'), findsOneWidget);

        // Capture live photo -> opens Step 3 (CheckinConfirmSheet).
        await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
        await tester.pumpAndSettle();
        expect(photoService.captureCalls, 1);
        expect(find.text('Siap Terverifikasi'), findsOneWidget);
        expect(find.text('22:34:09 WIB'), findsOneWidget);
        expect(find.text('a3f9c120...f68b4d'), findsOneWidget);

        await tester.enterText(
          find.byType(TextField),
          'Gerbang terkunci rapat',
        );
        await tester.ensureVisible(find.text('Simpan ke Antrean Offline'));
        await tester.tap(find.text('Simpan ke Antrean Offline'));
        await tester.pumpAndSettle();

        expect(checkinRepo.submittedDrafts, hasLength(1));
        expect(
          checkinRepo.submittedDrafts.first.officerNote,
          'Gerbang terkunci rapat',
        );

        // Persistent offline pending-sync pill now appears on Officer map header.
        expect(find.text('1 Menunggu Sinkronisasi'), findsOneWidget);

        await tester.tap(find.text('Buka Antrean'));
        await tester.pumpAndSettle();
        expect(find.text('Antrean Sinkronisasi Offline'), findsOneWidget);
        expect(find.text('Pos Gerbang Utama'), findsWidgets);

        await tester.tap(find.text('Sinkronkan Sekarang'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(checkinRepo.syncNowCalls, 1);
        expect(
          find.textContaining('Sinkronisasi selesai: 1 berhasil, 0 tersisa.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'cannot bypass live photo capture when officer cancels camera',
      (tester) async {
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
              liveLocationProvider.overrideWith(
                (ref) => Stream<LocationReading?>.value(null),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: ForensicCameraScreen(
                site: _site(),
                checkpoint: _checkpoint(),
                qrRawPayload: _validQrPayload,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(checkinRepo.submittedDrafts, isEmpty);
        expect(find.text('Kirim Check-In'), findsNothing);
        expect(
          find.textContaining('Foto langsung dari kamera wajib diambil'),
          findsOneWidget,
        );
      },
    );
  });
}
