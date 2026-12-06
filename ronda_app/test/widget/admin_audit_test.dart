import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/repositories/checkin_repository.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_table_wide.dart';
import 'package:ronda_app/presentation/map/checkpoint_detail_sheet.dart';
import 'package:ronda_app/presentation/shared/evidence_photo_viewer.dart';
import 'package:ronda_app/presentation/sos/sos_history_list_view.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

final Uint8List _kAuditPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeAuditCheckinRepository implements CheckinRepository {
  _FakeAuditCheckinRepository({
    required List<PatrolCheckin> initialCheckins,
    required Map<String, List<CheckinAuditLog>> initialLogs,
  }) : _checkins = List<PatrolCheckin>.from(initialCheckins),
       _logs = {for (final entry in initialLogs.entries) entry.key: List<CheckinAuditLog>.from(entry.value)};

  final List<PatrolCheckin> _checkins;
  final Map<String, List<CheckinAuditLog>> _logs;
  int reviewCalls = 0;

  @override
  Future<List<PatrolCheckin>> fetchAuditQueue({required String siteId, AuditQueueFilter filter = const AuditQueueFilter()}) async {
    return _checkins
        .where((item) {
          if (item.siteId != siteId) return false;
          if (filter.effectiveStatuses != null && !filter.effectiveStatuses!.contains(item.effectiveStatus)) return false;
          if (filter.officerId != null && item.officerId != filter.officerId) return false;
          if (filter.checkpointId != null && item.checkpointId != filter.checkpointId) return false;
          if (filter.fromDate != null && item.capturedAtClient.isBefore(filter.fromDate!)) return false;
          if (filter.toDate != null && item.capturedAtClient.isAfter(filter.toDate!)) return false;
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<String> getEvidenceSignedUrl(String storagePath, {Duration expiresIn = const Duration(minutes: 15)}) async =>
      'https://signed.example.test/$storagePath';

  @override
  Future<PatrolCheckin> reviewCheckinManual({
    required String checkinId,
    required ManualReviewStatus decision,
    required String reviewNote,
  }) async {
    if (reviewNote.trim().length < 5) {
      throw const ValidationFailure(message: 'Catatan audit minimal 5 karakter.', code: 'REVIEW_NOTE_TOO_SHORT');
    }
    reviewCalls += 1;
    final idx = _checkins.indexWhere((c) => c.id == checkinId);
    final current = _checkins[idx];
    final nextEffective = decision == ManualReviewStatus.manualApproved
        ? EffectiveCheckinStatus.manualApproved
        : EffectiveCheckinStatus.manualRejected;
    final updated = PatrolCheckin(
      id: current.id,
      clientEventId: current.clientEventId,
      siteId: current.siteId,
      checkpointId: current.checkpointId,
      officerId: current.officerId,
      qrTokenVersionScanned: current.qrTokenVersionScanned,
      photoPath: current.photoPath,
      photoSha256: current.photoSha256,
      capturedAtClient: current.capturedAtClient,
      syncedAtServer: current.syncedAtServer,
      latitude: current.latitude,
      longitude: current.longitude,
      accuracyMeters: current.accuracyMeters,
      distanceMeters: current.distanceMeters,
      isMocked: current.isMocked,
      isOfflineSubmission: current.isOfflineSubmission,
      officerNote: current.officerNote,
      autoStatus: current.autoStatus,
      flagReasons: current.flagReasons,
      manualStatus: decision,
      reviewedBy: 'admin-1',
      reviewedAt: DateTime.utc(2026, 4, 21, 16, 0),
      reviewNote: reviewNote.trim(),
      effectiveStatus: nextEffective,
      createdAt: current.createdAt,
      checkpointCode: current.checkpointCode,
      checkpointName: current.checkpointName,
      officerName: current.officerName,
      reviewerName: 'Ketua RT 04',
    );
    _checkins[idx] = updated;
    _logs
        .putIfAbsent(checkinId, () => <CheckinAuditLog>[])
        .add(
          CheckinAuditLog(
            id: 'log-$reviewCalls',
            checkinId: checkinId,
            siteId: current.siteId,
            actorId: 'admin-1',
            actorName: 'Ketua RT 04',
            action: decision == ManualReviewStatus.manualApproved ? AuditAction.manualApproved : AuditAction.manualRejected,
            previousStatus: current.effectiveStatus.value,
            newStatus: nextEffective.value,
            note: reviewNote.trim(),
            createdAt: DateTime.utc(2026, 4, 21, 16, 0),
          ),
        );
    return updated;
  }

  @override
  Future<List<CheckinAuditLog>> fetchCheckinAuditLogs(String checkinId) async =>
      List<CheckinAuditLog>.unmodifiable(_logs[checkinId] ?? const <CheckinAuditLog>[]);

  @override
  Future<CheckinSubmitOutcome> submitCheckin(CheckinSubmissionDraft draft) => throw UnimplementedError();

  @override
  Stream<List<PatrolCheckin>> watchShiftCheckins({required String siteId, DateTime? since, String? officerId}) =>
      Stream.value(const <PatrolCheckin>[]);

  @override
  Stream<int> watchPendingOfflineCount(String siteId) => Stream.value(0);

  @override
  Future<List<OfflineQueueItem>> fetchPendingOfflineItems(String siteId) async => const <OfflineQueueItem>[];

  @override
  Future<SyncRunSummary> syncNow() async => const SyncRunSummary(syncedCount: 0, failedCount: 0, remainingCount: 0);

  @override
  Future<List<PatrolCheckin>> fetchEmptyHouseCheckins(String emptyHouseWatchId) async => const <PatrolCheckin>[];
}

Checkpoint _sampleCheckpoint() => Checkpoint(
  id: 'cp-2',
  siteId: 'site-1',
  code: 'POS-02',
  name: 'Gerbang Selatan',
  description: 'Akses kendaraan roda empat sisi selatan.',
  latitude: -6.2004,
  longitude: 106.8170,
  radiusMeters: 30,
  sortOrder: 2,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 4, 1),
);

PatrolCheckin _flaggedCheckin() => PatrolCheckin(
  id: 'chk-flagged',
  clientEventId: 'evt-1',
  siteId: 'site-1',
  checkpointId: 'cp-2',
  officerId: 'off-1',
  qrTokenVersionScanned: 1,
  qrToPhotoDistanceMeters: 18.4,
  qrToPhotoSeconds: 9,
  exifCapturedAt: DateTime.utc(2026, 4, 21, 15, 30, 12),
  photoPath: 'site-1/chk-flagged.jpg',
  photoSha256: 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90',
  capturedAtClient: DateTime.utc(2026, 4, 21, 15, 30, 12),
  syncedAtServer: DateTime.utc(2026, 4, 21, 15, 30, 40),
  latitude: -6.2007,
  longitude: 106.8172,
  accuracyMeters: 42.5,
  distanceMeters: 41.2,
  isMocked: false,
  isOfflineSubmission: true,
  officerNote: 'Hujan deras di sekitar gerbang selatan.',
  autoStatus: AutoVerificationStatus.flaggedReview,
  flagReasons: const <CheckinFlagReason>[CheckinFlagReason.outsideGeofenceBorderline, CheckinFlagReason.lowGpsAccuracy],
  effectiveStatus: EffectiveCheckinStatus.flaggedReview,
  createdAt: DateTime.utc(2026, 4, 21, 15, 30, 40),
  checkpointCode: 'POS-02',
  checkpointName: 'Gerbang Selatan',
  officerName: 'Petugas Jaga A',
);

PatrolCheckin _verifiedCheckin() => PatrolCheckin(
  id: 'chk-verified',
  clientEventId: 'evt-2',
  siteId: 'site-1',
  checkpointId: 'cp-2',
  officerId: 'off-2',
  qrTokenVersionScanned: 1,
  photoPath: 'site-1/chk-verified.jpg',
  photoSha256: 'f0e1d2c3b4a5968778695a4b3c2d1e0ff0e1d2c3b4a5968778695a4b3c2d1e0f',
  capturedAtClient: DateTime.utc(2026, 4, 21, 15, 45, 0),
  syncedAtServer: DateTime.utc(2026, 4, 21, 15, 45, 4),
  latitude: -6.2004,
  longitude: 106.8170,
  accuracyMeters: 8.0,
  distanceMeters: 3.4,
  isMocked: false,
  isOfflineSubmission: false,
  officerNote: '',
  autoStatus: AutoVerificationStatus.autoVerified,
  flagReasons: const <CheckinFlagReason>[],
  effectiveStatus: EffectiveCheckinStatus.autoVerified,
  createdAt: DateTime.utc(2026, 4, 21, 15, 45, 4),
  checkpointCode: 'POS-01',
  checkpointName: 'Gerbang Utama',
  officerName: 'Petugas Jaga B',
);

List<SiteMemberDetail> _sampleMembers() => <SiteMemberDetail>[
  SiteMemberDetail(
    membership: SiteMembership(
      id: 'mem-off-1',
      siteId: 'site-1',
      userId: 'off-1',
      role: SiteRole.officer,
      status: MembershipStatus.active,
      unitAddress: 'Pos Induk',
      joinedAt: DateTime.utc(2026, 4, 1),
    ),
    profile: UserProfile(id: 'off-1', fullName: 'Petugas Jaga A', phoneWhatsapp: '0811111111', createdAt: DateTime.utc(2026, 4, 1)),
  ),
  SiteMemberDetail(
    membership: SiteMembership(
      id: 'mem-off-2',
      siteId: 'site-1',
      userId: 'off-2',
      role: SiteRole.officer,
      status: MembershipStatus.active,
      unitAddress: 'Pos Selatan',
      joinedAt: DateTime.utc(2026, 4, 1),
    ),
    profile: UserProfile(id: 'off-2', fullName: 'Petugas Jaga B', phoneWhatsapp: '0822222222', createdAt: DateTime.utc(2026, 4, 1)),
  ),
];

Widget _testPhotoBuilder(BuildContext context, String signedUrl) => Container(
  key: const ValueKey('mock_evidence_photo'),
  color: const Color(0xFF1F2937),
  alignment: Alignment.center,
  child: Text(signedUrl, style: const TextStyle(color: Colors.white, fontSize: 12)),
);

void main() {
  test('sortAuditCheckins sorts by flag, time, checkpoint, and officer cleanly', () {
    final flagged = _flaggedCheckin();
    final verified = _verifiedCheckin();
    expect(primaryFlagLabelForCheckin(verified), 'Tanpa Kendala');

    final byFlag = sortAuditCheckins([verified, flagged], column: AuditSortColumn.flag, ascending: true);
    expect(byFlag.first.id, flagged.id);

    final byTimeDesc = sortAuditCheckins([flagged, verified], column: AuditSortColumn.time, ascending: false);
    expect(byTimeDesc.first.id, verified.id);

    final byCheckpointAsc = sortAuditCheckins([flagged, verified], column: AuditSortColumn.checkpoint, ascending: true);
    expect(byCheckpointAsc.first.id, verified.id);
  });

  testWidgets('Mobile 390px AdminAuditListScreen sorts, shows Tanpa Kendala, opens detail, validates note, and approves', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _FakeAuditCheckinRepository(
      initialCheckins: [_flaggedCheckin(), _verifiedCheckin()],
      initialLogs: {
        'chk-flagged': [
          CheckinAuditLog(
            id: 'log-auto-1',
            checkinId: 'chk-flagged',
            siteId: 'site-1',
            action: AuditAction.autoEvaluated,
            newStatus: EffectiveCheckinStatus.flaggedReview.value,
            note: 'Jarak 41.2 m melewati radius geofence 30 m.',
            createdAt: DateTime.utc(2026, 4, 21, 15, 30, 40),
          ),
        ],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          checkinRepositoryProvider.overrideWithValue(repo),
          siteMembersProvider('site-1').overrideWith((ref) => Stream.value(_sampleMembers())),
          siteCheckpointsProvider((siteId: 'site-1', activeOnly: false)).overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
          mapNetworkTilesEnabledProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: AdminAuditListScreen(siteId: 'site-1', evidenceImageBuilder: _testPhotoBuilder)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tabel Audit Patroli'), findsOneWidget);
    expect(find.text('Petugas Jaga A'), findsOneWidget);
    expect(find.text('Petugas Jaga B'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Ditolak Otomatis'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada pemeriksaan ditemukan'), findsOneWidget);

    await tester.tap(find.text('Tampilkan Semua'));
    await tester.pumpAndSettle();
    expect(find.text('Petugas Jaga A'), findsOneWidget);
    expect(find.text('Petugas Jaga B'), findsOneWidget);
    expect(find.text('Kendala: Tanpa Kendala'), findsOneWidget);

    // Tap flagged row to open detail screen.
    await tester.tap(find.text('Petugas Jaga A'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('Metadata Forensik (Dual-GPS · EXIF · SHA-256)'), findsOneWidget);
    expect(find.text('18.4 m · 9 dtk'), findsOneWidget);
    expect(find.text('Jarak 41.2 m melewati radius geofence 30 m.'), findsOneWidget);

    await tester.ensureVisible(find.text('Setujui Pemeriksaan'));
    await tester.tap(find.text('Setujui Pemeriksaan'));
    await tester.pumpAndSettle();
    expect(find.text('Setujui Pemeriksaan'), findsWidgets);

    await tester.enterText(find.byType(TextFormField), 'Oke');
    await tester.tap(find.text('Konfirmasi Setujui'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan audit minimal 5 karakter.'), findsOneWidget);
    expect(repo.reviewCalls, 0);

    const note = 'Foto jelas di Pos 2, GPS meleset karena hujan';
    await tester.enterText(find.byType(TextFormField), note);
    await tester.tap(find.text('Konfirmasi Setujui'));
    await tester.pumpAndSettle();

    expect(repo.reviewCalls, 1);
    expect(find.text('Disetujui Admin'), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wide 1024px Dark Mode renders 2-pane split Tabel Audit Patroli + live Inspector and rejects with note', (tester) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _FakeAuditCheckinRepository(
      initialCheckins: [_flaggedCheckin(), _verifiedCheckin()],
      initialLogs: const {},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          checkinRepositoryProvider.overrideWithValue(repo),
          siteMembersProvider('site-1').overrideWith((ref) => Stream.value(_sampleMembers())),
          siteCheckpointsProvider((siteId: 'site-1', activeOnly: false)).overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
          mapNetworkTilesEnabledProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: AdminAuditListScreen(
              siteId: 'site-1',
              initialPreset: AuditFilterPreset.all,
              evidenceImageBuilder: _testPhotoBuilder,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdminAuditSplitWorkspace), findsOneWidget);
    expect(find.byType(AdminAuditInspectorPane), findsOneWidget);
    expect(find.text('Tanpa Kendala'), findsOneWidget);

    // Sort by Waktu header and select verified row into live inspector.
    await tester.tap(find.text('Waktu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Petugas Jaga B').first);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tolak Pemeriksaan'));
    await tester.tap(find.text('Tolak Pemeriksaan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Foto terlalu gelap untuk memastikan area gerbang');
    await tester.tap(find.text('Konfirmasi Tolak'));
    await tester.pumpAndSettle();

    expect(repo.reviewCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CheckpointDetailSheet exposes Lihat Bukti & Audit for Admin', (tester) async {
    var auditOpened = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: CheckpointDetailSheet(
            checkpoint: _sampleCheckpoint(),
            role: SiteRole.admin,
            visualStatus: CheckpointVisualStatus.upcoming,
            onOpenAudit: () => auditOpened = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lihat Bukti & Audit'), findsOneWidget);
    await tester.tap(find.text('Lihat Bukti & Audit'));
    await tester.pumpAndSettle();
    expect(auditOpened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AdminAuditListScreen switches between Log Patroli Pos and Log SOS with evidence preview',
    (tester) async {
      final repo = _FakeAuditCheckinRepository(
        initialCheckins: [_flaggedCheckin()],
        initialLogs: const {},
      );
      final resolvedSos = SosEvent(
        id: 'sos-audit-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: SosCategory.kebakaran,
        tier: SosTier.massal,
        broadcastRadiusMeters: 200,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 0),
        latitude: -6.2005,
        longitude: 106.8171,
        addressNote: 'Blok C4 No. 12',
        note: 'Asap tebal di pos listrik.',
        status: SosStatus.resolved,
        triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
        acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 2),
        resolvedAt: DateTime.utc(2026, 4, 21, 15, 11),
        resolutionNote: 'Listrik dimatikan dan kondisi aman.',
        resolutionPhotoPath: 'site-1/sos/off-1/resolved_audit.jpg',
        responderId: 'off-1',
        responderName: 'Petugas Jaga A',
        reporterName: 'Warga Blok C4',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkinRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider('site-1').overrideWith((_) => Stream.value(_sampleMembers())),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: false))
                .overrideWith((_) => Stream.value([_sampleCheckpoint()])),
            sosHistoryProvider('site-1').overrideWith((_) => Stream.value([resolvedSos])),
            sosEvidenceSignedUrlProvider('site-1/sos/off-1/resolved_audit.jpg')
                .overrideWith((_) async => 'https://signed.example.test/resolved_audit.jpg'),
            evidenceImageProviderOverride.overrideWithValue((_) => MemoryImage(_kAuditPng)),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: AdminAuditListScreen(
                siteId: 'site-1',
                evidenceImageBuilder: _testPhotoBuilder,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on Log Patroli Pos.
      expect(find.text('Log Patroli Pos'), findsOneWidget);
      expect(find.text('Log SOS'), findsOneWidget);
      expect(find.textContaining('Gerbang Selatan'), findsOneWidget);

      // Switch to Log SOS and verify SosHistoryListView content.
      await tester.tap(find.text('Log SOS'));
      await tester.pumpAndSettle();
      expect(find.byType(SosHistoryListView), findsOneWidget);
      expect(find.text('Kebakaran'), findsOneWidget);
      expect(find.text('Darurat Massal'), findsOneWidget);
      expect(find.text('Listrik dimatikan dan kondisi aman.'), findsOneWidget);
      expect(find.byType(EvidencePhotoPreview), findsOneWidget);

      // Filter by Selesai inside Log SOS, then switch back to Log Patroli Pos.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Kebakaran'), findsOneWidget);

      await tester.tap(find.text('Log Patroli Pos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gerbang Selatan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
