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
import 'package:ronda_app/domain/repositories/checkin_repository.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/map/checkpoint_detail_sheet.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

class _FakeAuditCheckinRepository implements CheckinRepository {
  _FakeAuditCheckinRepository({
    required List<PatrolCheckin> initialCheckins,
    required Map<String, List<CheckinAuditLog>> initialLogs,
  }) : _checkins = List<PatrolCheckin>.from(initialCheckins),
       _logs = {
         for (final entry in initialLogs.entries)
           entry.key: List<CheckinAuditLog>.from(entry.value),
       };

  final List<PatrolCheckin> _checkins;
  final Map<String, List<CheckinAuditLog>> _logs;
  int reviewCalls = 0;

  @override
  Future<List<PatrolCheckin>> fetchAuditQueue({
    required String siteId,
    AuditQueueFilter filter = const AuditQueueFilter(),
  }) async {
    return _checkins
        .where((item) {
          if (item.siteId != siteId) return false;
          if (filter.effectiveStatuses != null &&
              !filter.effectiveStatuses!.contains(item.effectiveStatus)) {
            return false;
          }
          if (filter.officerId != null && item.officerId != filter.officerId) {
            return false;
          }
          if (filter.checkpointId != null &&
              item.checkpointId != filter.checkpointId) {
            return false;
          }
          if (filter.fromDate != null &&
              item.capturedAtClient.isBefore(filter.fromDate!)) {
            return false;
          }
          if (filter.toDate != null &&
              item.capturedAtClient.isAfter(filter.toDate!)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<String> getEvidenceSignedUrl(
    String storagePath, {
    Duration expiresIn = const Duration(minutes: 15),
  }) async {
    return 'https://signed.example.test/$storagePath';
  }

  @override
  Future<PatrolCheckin> reviewCheckinManual({
    required String checkinId,
    required ManualReviewStatus decision,
    required String reviewNote,
  }) async {
    if (reviewNote.trim().length < 5) {
      throw const ValidationFailure(
        message: 'Catatan audit minimal 5 karakter.',
        code: 'REVIEW_NOTE_TOO_SHORT',
      );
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
            action: decision == ManualReviewStatus.manualApproved
                ? AuditAction.manualApproved
                : AuditAction.manualRejected,
            previousStatus: current.effectiveStatus.value,
            newStatus: nextEffective.value,
            note: reviewNote.trim(),
            createdAt: DateTime.utc(2026, 4, 21, 16, 0),
          ),
        );
    return updated;
  }

  @override
  Future<List<CheckinAuditLog>> fetchCheckinAuditLogs(String checkinId) async {
    return List<CheckinAuditLog>.unmodifiable(
      _logs[checkinId] ?? const <CheckinAuditLog>[],
    );
  }

  @override
  Future<CheckinSubmitOutcome> submitCheckin(CheckinSubmissionDraft draft) =>
      throw UnimplementedError();

  @override
  Stream<List<PatrolCheckin>> watchShiftCheckins({
    required String siteId,
    DateTime? since,
    String? officerId,
  }) => Stream.value(const <PatrolCheckin>[]);

  @override
  Stream<int> watchPendingOfflineCount(String siteId) => Stream.value(0);

  @override
  Future<List<OfflineQueueItem>> fetchPendingOfflineItems(String siteId) async =>
      const <OfflineQueueItem>[];

  @override
  Future<SyncRunSummary> syncNow() async =>
      const SyncRunSummary(syncedCount: 0, failedCount: 0, remainingCount: 0);

  @override
  Future<List<PatrolCheckin>> fetchEmptyHouseCheckins(
    String emptyHouseWatchId,
  ) async => const <PatrolCheckin>[];
}

Site _sampleSite() => Site(
  id: 'site-1',
  name: 'Perumahan Cendana',
  siteType: SiteType.perumahan,
  addressSummary: 'RW 04 Kelurahan Cendana',
  inviteCode: 'CNDN26',
  requireJoinApproval: true,
  centerLat: -6.2000,
  centerLng: 106.8166,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 2,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 4, 1),
);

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
  targetTimeLocal: '23:00',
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
  flagReasons: const <CheckinFlagReason>[
    CheckinFlagReason.outsideGeofenceBorderline,
    CheckinFlagReason.lowGpsAccuracy,
  ],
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
  checkpointCode: 'POS-02',
  checkpointName: 'Gerbang Selatan',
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
    profile: UserProfile(
      id: 'off-1',
      fullName: 'Petugas Jaga A',
      phoneWhatsapp: '0811111111',
      createdAt: DateTime.utc(2026, 4, 1),
    ),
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
    profile: UserProfile(
      id: 'off-2',
      fullName: 'Petugas Jaga B',
      phoneWhatsapp: '0822222222',
      createdAt: DateTime.utc(2026, 4, 1),
    ),
  ),
];

Widget _testPhotoBuilder(BuildContext context, String signedUrl) {
  return Container(
    key: const ValueKey('mock_evidence_photo'),
    color: const Color(0xFF1F2937),
    alignment: Alignment.center,
    child: Text(
      signedUrl,
      style: const TextStyle(color: Colors.white, fontSize: 12),
    ),
  );
}

void main() {
  testWidgets(
    'AdminAuditListScreen filters queue, opens detail on narrow mobile, validates note, and reflects manual approval in audit trail',
    (tester) async {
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
            siteMembersProvider('site-1').overrideWith(
              (ref) => Stream.value(_sampleMembers()),
            ),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: false))
                .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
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

      // Default preset is Perlu Tinjauan: only flagged check-in appears.
      expect(find.text('Perlu Tinjauan'), findsWidgets);
      expect(find.text('Petugas Jaga A'), findsOneWidget);
      expect(find.text('Petugas Jaga B'), findsNothing);

      // Switch to Ditolak Otomatis -> empty state with reset action.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ditolak Otomatis'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada check-in ditemukan'), findsOneWidget);
      expect(find.text('Tampilkan Semua'), findsOneWidget);

      // Reset to Semua -> both check-ins appear.
      await tester.tap(find.text('Tampilkan Semua'));
      await tester.pumpAndSettle();
      expect(find.text('Petugas Jaga A'), findsOneWidget);
      expect(find.text('Petugas Jaga B'), findsOneWidget);

      // Tap flagged check-in to inspect evidence detail screen.
      await tester.tap(find.text('Petugas Jaga A'));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Tabel Metadata Forensik'), findsOneWidget);
      expect(find.text('Alasan Flag Otomatis'), findsOneWidget);
      expect(find.text('Riwayat Log Audit'), findsOneWidget);
      // Verify narrow (< 600 dp) single-column stacked layout: photo above forensic table.
      final narrowPhotoRect = tester.getRect(find.byType(InteractiveViewer));
      final narrowForensicRect = tester.getRect(
        find.text('Tabel Metadata Forensik'),
      );
      expect(narrowPhotoRect.bottom, lessThanOrEqualTo(narrowForensicRect.top));
      expect(
        find.text('Jarak 41.2 m melewati radius geofence 30 m.'),
        findsOneWidget,
      );

      // Open Setujui Manual dialog, verify < 5 chars validation, then submit valid note.
      await tester.tap(find.text('Setujui Manual'));
      await tester.pumpAndSettle();
      expect(find.text('Setujui Manual (Override)'), findsOneWidget);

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
    },
  );

  testWidgets(
    'AdminAuditDetailScreen supports manual rejection override and wide 2-column dark layout',
    (tester) async {
      final repo = _FakeAuditCheckinRepository(
        initialCheckins: [_verifiedCheckin()],
        initialLogs: {
          'chk-verified': [
            CheckinAuditLog(
              id: 'log-auto-2',
              checkinId: 'chk-verified',
              siteId: 'site-1',
              action: AuditAction.autoEvaluated,
              newStatus: EffectiveCheckinStatus.autoVerified.value,
              note: 'Semua pemeriksaan otomatis lolos.',
              createdAt: DateTime.utc(2026, 4, 21, 15, 45, 4),
            ),
          ],
        },
      );

      tester.view.physicalSize = const Size(720, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            checkinRepositoryProvider.overrideWithValue(repo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: false))
                .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: AdminAuditDetailScreen(
              siteId: 'site-1',
              checkin: _verifiedCheckin(),
              evidenceImageBuilder: _testPhotoBuilder,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify >= 600 dp 2-column Row layout: photo left of forensic table.
      final photoRect = tester.getRect(find.byType(InteractiveViewer));
      final forensicRect = tester.getRect(find.text('Tabel Metadata Forensik'));
      expect(photoRect.right, lessThanOrEqualTo(forensicRect.left));

      // Reject false negative manually.
      await tester.tap(find.text('Tolak Manual'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Foto gelap dan bukan area Gerbang Selatan',
      );
      await tester.tap(find.text('Konfirmasi Tolak'));
      await tester.pumpAndSettle();

      expect(repo.reviewCalls, 1);
      expect(find.text('Ditolak Admin'), findsOneWidget);
      expect(
        find.text('Foto gelap dan bukan area Gerbang Selatan'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Admin RoleShell toggles Antrean Audit and Peta Pos, and CheckpointDetailSheet exposes Lihat Bukti & Audit for Admin',
    (tester) async {
      final site = _sampleSite();
      final adminMembership = SiteMembershipWithSite(
        site: site,
        membership: SiteMembership(
          id: 'mem-admin',
          siteId: site.id,
          userId: 'admin-1',
          role: SiteRole.admin,
          status: MembershipStatus.active,
          unitAddress: 'Sekretariat',
          joinedAt: DateTime.utc(2026, 4, 1),
        ),
      );
      final repo = _FakeAuditCheckinRepository(
        initialCheckins: [_flaggedCheckin()],
        initialLogs: const {},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(adminMembership),
            checkinRepositoryProvider.overrideWithValue(repo),
            siteMembersProvider(site.id).overrideWith(
              (ref) => Stream.value(_sampleMembers()),
            ),
            siteCheckpointsProvider((siteId: site.id, activeOnly: false))
                .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
            siteCheckpointsProvider((siteId: site.id, activeOnly: true))
                .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
            sitePatrolSummaryProvider(site.id).overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RoleShell(role: SiteRole.admin),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Antrean Audit'), findsOneWidget);
      expect(find.text('Peta Pos'), findsOneWidget);
      expect(find.text('Petugas Jaga A'), findsOneWidget);

      await tester.tap(find.text('Peta Pos'));
      await tester.pumpAndSettle();
      expect(find.byType(FlutterMap), findsOneWidget);

      // Verify CheckpointDetailSheet Admin audit CTA.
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
    },
  );
}
