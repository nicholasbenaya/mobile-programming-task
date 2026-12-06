import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/report_repository.dart';
import 'package:ronda_app/presentation/map/patrol_map_canvas.dart';
import 'package:ronda_app/presentation/reports/empty_house_checkin_screen.dart';
import 'package:ronda_app/presentation/reports/empty_house_list_view.dart';
import 'package:ronda_app/presentation/reports/incident_report_card.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/shared/evidence_photo_viewer.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

class _FakeReportRepository implements ReportRepository {
  _FakeReportRepository({
    List<IncidentReport>? initialReports,
    List<EmptyHouseWatch>? initialWatches,
    this.throwOnReports = false,
    this.throwOnSignedUrl = false,
  }) : _reports = List<IncidentReport>.from(initialReports ?? const []),
       _watches = List<EmptyHouseWatch>.from(initialWatches ?? const []);

  final List<IncidentReport> _reports;
  final List<EmptyHouseWatch> _watches;
  final bool throwOnReports;
  final bool throwOnSignedUrl;

  int submitReportCalls = 0;
  bool? lastReportAnonymous;
  int triageCalls = 0;
  String? lastTriageSiteId;
  String? lastTriageLocalPhotoPath;
  Uint8List? lastTriagePhotoBytes;
  final Map<String, int> signedUrlCallCounts = <String, int>{};
  int createWatchCalls = 0;
  int reviewWatchCalls = 0;
  int returnedCalls = 0;
  int cancelWatchCalls = 0;

  @override
  Stream<List<IncidentReport>> watchIncidentReports({
    required String siteId,
    IncidentReportFilter filter = const IncidentReportFilter(),
  }) {
    if (throwOnReports) {
      return Stream<List<IncidentReport>>.error(
        const NetworkFailure(message: 'Jaringan terputus saat memuat laporan.'),
      );
    }
    final filtered = _reports
        .where((r) {
          if (r.siteId != siteId) return false;
          if (filter.status != null && r.status != filter.status) return false;
          if (filter.category != null && r.category != filter.category) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
    return Stream.value(filtered);
  }

  @override
  Future<IncidentReport> submitIncidentReport({
    required String siteId,
    required IncidentCategory category,
    required String title,
    required String description,
    required String localPhotoPath,
    required double latitude,
    required double longitude,
    bool isAnonymous = false,
    String? clientEventId,
  }) async {
    submitReportCalls += 1;
    lastReportAnonymous = isAnonymous;
    final created = IncidentReport(
      id: 'rep-$submitReportCalls',
      siteId: siteId,
      reporterId: 'res-1',
      category: category,
      title: title,
      description: description,
      photoPath: localPhotoPath,
      latitude: latitude,
      longitude: longitude,
      status: IncidentStatus.open,
      isAnonymous: isAnonymous,
      createdAt: DateTime.utc(2026, 4, 21, 12),
      updatedAt: DateTime.utc(2026, 4, 21, 12),
      reporterName: 'Warga Blok C4',
    );
    _reports.insert(0, created);
    return created;
  }

  @override
  Future<IncidentReport> updateReportStatus({
    required String reportId,
    required IncidentStatus status,
    String? siteId,
    String? resolutionNote,
    Uint8List? resolutionPhotoBytes,
    String? localResolutionPhotoPath,
  }) async {
    triageCalls += 1;
    lastTriageSiteId = siteId;
    lastTriageLocalPhotoPath = localResolutionPhotoPath;
    lastTriagePhotoBytes = resolutionPhotoBytes;
    final idx = _reports.indexWhere((r) => r.id == reportId);
    final current = _reports[idx];
    final hasPhoto =
        (resolutionPhotoBytes != null && resolutionPhotoBytes.isNotEmpty) ||
        (localResolutionPhotoPath != null &&
            localResolutionPhotoPath.trim().isNotEmpty);
    final updated = IncidentReport(
      id: current.id,
      siteId: current.siteId,
      reporterId: current.reporterId,
      category: current.category,
      title: current.title,
      description: current.description,
      photoPath: current.photoPath,
      latitude: current.latitude,
      longitude: current.longitude,
      status: status,
      isAnonymous: current.isAnonymous,
      handledBy: 'off-1',
      resolutionNote: resolutionNote,
      resolutionPhotoPath: hasPhoto
          ? '${siteId ?? current.siteId}/incidents/off-1/resolution_${current.id}.jpg'
          : current.resolutionPhotoPath,
      resolvedAt: status == IncidentStatus.resolved
          ? DateTime.utc(2026, 4, 21, 13)
          : null,
      createdAt: current.createdAt,
      updatedAt: DateTime.utc(2026, 4, 21, 13),
      reporterName: current.reporterName,
      handledByName: 'Petugas Jaga A',
    );
    _reports[idx] = updated;
    return updated;
  }

  @override
  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) async {
    signedUrlCallCounts[storagePath] =
        (signedUrlCallCounts[storagePath] ?? 0) + 1;
    if (throwOnSignedUrl) {
      throw const NetworkFailure(message: 'Gagal membuat tautan foto bukti.');
    }
    return 'https://signed.example.test/$storagePath';
  }

  @override
  Stream<List<EmptyHouseWatch>> watchEmptyHouseWatches(String siteId) =>
      Stream.value(_watches.where((w) => w.siteId == siteId).toList());

  @override
  Future<EmptyHouseWatch> createEmptyHouseWatch({
    required String siteId,
    required String houseLabel,
    required double latitude,
    required double longitude,
    required DateTime startDate,
    required DateTime endDate,
    required String emergencyContact,
    String notes = '',
  }) async {
    createWatchCalls += 1;
    final created = EmptyHouseWatch(
      id: 'watch-new-$createWatchCalls',
      siteId: siteId,
      residentId: 'res-1',
      houseLabel: houseLabel,
      latitude: latitude,
      longitude: longitude,
      startDate: startDate,
      endDate: endDate,
      emergencyContact: emergencyContact,
      notes: notes,
      status: EmptyHouseStatus.pendingApproval,
      createdAt: DateTime.utc(2026, 4, 21, 12),
      residentName: 'Warga Blok C4',
    );
    _watches.insert(0, created);
    return created;
  }

  @override
  Future<EmptyHouseWatch> reviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    String note = '',
  }) async {
    reviewWatchCalls += 1;
    return _updateWatch(
      watchId,
      approve ? EmptyHouseStatus.active : EmptyHouseStatus.rejected,
      reviewNote: note,
    );
  }

  @override
  Future<EmptyHouseWatch> markResidentReturned(String watchId) async {
    returnedCalls += 1;
    return _updateWatch(watchId, EmptyHouseStatus.returned);
  }

  @override
  Future<EmptyHouseWatch> cancelEmptyHouseWatch(String watchId) async {
    cancelWatchCalls += 1;
    return _updateWatch(watchId, EmptyHouseStatus.cancelled);
  }

  EmptyHouseWatch _updateWatch(
    String id,
    EmptyHouseStatus nextStatus, {
    String? reviewNote,
  }) {
    final idx = _watches.indexWhere((w) => w.id == id);
    final current = _watches[idx];
    final updated = EmptyHouseWatch(
      id: current.id,
      siteId: current.siteId,
      residentId: current.residentId,
      houseLabel: current.houseLabel,
      latitude: current.latitude,
      longitude: current.longitude,
      startDate: current.startDate,
      endDate: current.endDate,
      emergencyContact: current.emergencyContact,
      notes: current.notes,
      status: nextStatus,
      reviewNote: reviewNote ?? current.reviewNote,
      createdAt: current.createdAt,
      residentName: current.residentName,
    );
    _watches[idx] = updated;
    return updated;
  }
}

class _FakeCheckinRepository extends UnconfiguredCheckinRepository {
  _FakeCheckinRepository({List<PatrolCheckin>? initial})
    : _checkins = List<PatrolCheckin>.from(initial ?? const []);

  final List<PatrolCheckin> _checkins;
  CheckinSubmissionDraft? lastSubmittedDraft;

  @override
  Future<CheckinSubmitOutcome> submitCheckin(
    CheckinSubmissionDraft draft,
  ) async {
    lastSubmittedDraft = draft;
    final created = PatrolCheckin(
      id: 'chk-${_checkins.length + 1}',
      clientEventId: draft.clientEventId,
      siteId: draft.siteId,
      checkpointId: draft.checkpointId,
      emptyHouseWatchId: draft.emptyHouseWatchId,
      officerId: 'off-1',
      qrTokenVersionScanned: 0,
      photoPath: draft.localPhotoPath,
      photoSha256: draft.photoSha256,
      capturedAtClient: draft.capturedAtClient,
      syncedAtServer: draft.capturedAtClient,
      latitude: draft.latitude,
      longitude: draft.longitude,
      accuracyMeters: draft.accuracyMeters,
      distanceMeters: 6.0,
      isMocked: draft.isMocked,
      isOfflineSubmission: false,
      officerNote: draft.officerNote,
      autoStatus: AutoVerificationStatus.autoVerified,
      flagReasons: const [],
      effectiveStatus: EffectiveCheckinStatus.autoVerified,
      createdAt: draft.capturedAtClient,
      officerName: 'Petugas Jaga A',
    );
    _checkins.insert(0, created);
    return CheckinSubmitOutcome(syncedCheckin: created);
  }

  @override
  Future<List<PatrolCheckin>> fetchEmptyHouseCheckins(
    String emptyHouseWatchId,
  ) async => _checkins
      .where((c) => c.emptyHouseWatchId == emptyHouseWatchId)
      .toList(growable: false);
}

class _FakeForensicPhotoService extends ForensicPhotoService {
  @override
  Future<ProcessedForensicPhoto?> captureLivePhotoAndProcess({
    required String clientEventId,
  }) async => ProcessedForensicPhoto(
    localFilePath: '/tmp/empty_house_check.jpg',
    sha256Hex: 'a' * 64,
    sizeBytes: 120000,
    capturedAtUtc: DateTime.now().toUtc(),
    monotonicMs: 12345,
  );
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
        unitAddress: 'Blok C4 No. 12',
        joinedAt: DateTime.utc(2026, 4, 1),
      ),
    );

EmptyHouseWatch _watch({
  required String id,
  required String residentId,
  required String houseLabel,
  required String residentName,
  EmptyHouseStatus status = EmptyHouseStatus.active,
}) => EmptyHouseWatch(
  id: id,
  siteId: 'site-1',
  residentId: residentId,
  houseLabel: houseLabel,
  latitude: -6.2003,
  longitude: 106.8168,
  startDate: DateTime.utc(2026, 4, 21),
  endDate: DateTime.utc(2026, 4, 25),
  emergencyContact: '081234567890',
  notes: 'Lampu teras otomatis menyala.',
  status: status,
  createdAt: DateTime.utc(2026, 4, 20),
  residentName: residentName,
);

final Uint8List _kTransparentPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  testWidgets(
    'Resident submits anonymous Laporan Lingkungan (5+1 categories), sees Warga (Anonim), creates Titip Rumah, and sees officer photo history',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ownWatch = _watch(
        id: 'w-own',
        residentId: 'res-1',
        houseLabel: 'Blok C4 No. 12',
        residentName: 'Warga C4',
        status: EmptyHouseStatus.active,
      );
      final otherResidentWatch = _watch(
        id: 'w-other',
        residentId: 'res-2',
        houseLabel: 'Blok Z9 No. 99',
        residentName: 'Warga Z9',
        status: EmptyHouseStatus.active,
      );
      final reportRepo = _FakeReportRepository(
        initialWatches: [ownWatch, otherResidentWatch],
      );
      final checkinRepo = _FakeCheckinRepository(
        initial: [
          PatrolCheckin(
            id: 'chk-1',
            clientEventId: 'evt-1',
            siteId: 'site-1',
            emptyHouseWatchId: 'w-own',
            officerId: 'off-1',
            qrTokenVersionScanned: 0,
            photoPath: 'site-1/eh-1.jpg',
            photoSha256: 'b' * 64,
            capturedAtClient: DateTime.utc(2026, 4, 21, 14, 0),
            syncedAtServer: DateTime.utc(2026, 4, 21, 14, 1),
            latitude: -6.2003,
            longitude: 106.8168,
            accuracyMeters: 8.0,
            distanceMeters: 5.0,
            isMocked: false,
            isOfflineSubmission: false,
            officerNote: 'Pagar terkunci aman.',
            autoStatus: AutoVerificationStatus.autoVerified,
            flagReasons: const [],
            effectiveStatus: EffectiveCheckinStatus.autoVerified,
            createdAt: DateTime.utc(2026, 4, 21, 14, 0),
            officerName: 'Petugas Jaga A',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reportRepositoryProvider.overrideWithValue(reportRepo),
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ReportsHubScreen(
                activeMembership: _membership(SiteRole.resident, 'res-1'),
                reportPhotoPicker: (_) async => '/tmp/lampu_mati.jpg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Anti-duplicate info + create anonymous report with V3 category.
      expect(find.textContaining('tidak dilaporkan berulang'), findsOneWidget);
      expect(find.text('Belum ada laporan lingkungan'), findsOneWidget);
      await tester.tap(find.text('Buat Laporan').first);
      await tester.pumpAndSettle();

      expect(find.text('Lampu, Air & Internet'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Judul Laporan'),
        'Lampu PJU Blok B2 padam',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Deskripsi Kondisi'),
        'Lampu jalan mati sejak pukul 19.00 WIB dekat pertigaan.',
      );
      await tester.scrollUntilVisible(
        find.text('Sembunyikan Nama Saya'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Sembunyikan Nama Saya'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      expect(find.text('Foto bukti siap dikirim.'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Kirim Laporan'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Kirim Laporan'));
      await tester.pumpAndSettle();

      expect(reportRepo.submitReportCalls, 1);
      expect(reportRepo.lastReportAnonymous, isTrue);
      expect(find.text('Lampu PJU Blok B2 padam'), findsOneWidget);
      expect(find.textContaining('Warga (Anonim)'), findsOneWidget);

      // Switch to Titip Rumah: Resident MUST NOT see site-wide count or other resident's watch.
      expect(find.text('Titip Rumah'), findsOneWidget);
      await tester.tap(find.text('Titip Rumah'));
      await tester.pumpAndSettle();

      expect(find.text('Blok C4 No. 12'), findsOneWidget);
      expect(find.text('Blok Z9 No. 99'), findsNothing);
      expect(find.text('Riwayat Pantauan Petugas (1)'), findsOneWidget);

      // Clear previous SnackBar and scroll button cleanly into view before tapping.
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Saya Sudah Kembali ke Rumah'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saya Sudah Kembali ke Rumah'));
      await tester.pumpAndSettle();
      expect(reportRepo.returnedCalls, 1);
      expect(find.text('Sudah Kembali ke Rumah'), findsOneWidget);

      // Create new pending Titip Rumah request.
      await tester.tap(find.text('Ajukan Titip Rumah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(
          TextFormField,
          'Kontak Darurat (WhatsApp / Telepon)',
        ),
        '081299988877',
      );
      await tester.scrollUntilVisible(
        find.text('Kirim Pengajuan Titip Rumah'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Kirim Pengajuan Titip Rumah'));
      await tester.pumpAndSettle();

      expect(reportRepo.createWatchCalls, 1);
      expect(find.text('Menunggu Persetujuan Pengurus'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Admin sees real identity on anonymous report, triages it, and approves pending Titip Rumah in Dark Mode',
    (tester) async {
      final anonymousReport = IncidentReport(
        id: 'rep-anon',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: IncidentCategory.orangMencurigakan,
        title: 'Kendaraan Asing Parkir Lama',
        description: 'Terparkir di depan Blok B sejak malam.',
        photoPath: 'site-1/rep-anon.jpg',
        latitude: -6.2,
        longitude: 106.8166,
        status: IncidentStatus.open,
        isAnonymous: true,
        createdAt: DateTime.utc(2026, 4, 21, 10),
        updatedAt: DateTime.utc(2026, 4, 21, 10),
        reporterName: 'Warga Blok A',
      );
      final pendingWatch = _watch(
        id: 'w-pending',
        residentId: 'res-2',
        houseLabel: 'Blok Z9 No. 99',
        residentName: 'Warga Z9',
        status: EmptyHouseStatus.pendingApproval,
      );
      final reportRepo = _FakeReportRepository(
        initialReports: [anonymousReport],
        initialWatches: [pendingWatch],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reportRepositoryProvider.overrideWithValue(reportRepo),
            checkinRepositoryProvider.overrideWithValue(
              _FakeCheckinRepository(),
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            evidenceImageProviderOverride.overrideWithValue(
              (_) => MemoryImage(_kTransparentPng),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ReportsHubScreen(
                activeMembership: _membership(SiteRole.admin, 'admin-1'),
                reportPhotoPicker: (_) async => '/tmp/triage_selesai.jpg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Staff sees real reporter identity alongside anonymous indicator.
      expect(
        find.textContaining('Warga Blok A (Anonim ke Warga)'),
        findsOneWidget,
      );

      // Triage report to Selesai (photo required for closure).
      final reportListScrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Tindak Lanjuti'),
        200,
        scrollable: reportListScrollable,
      );
      await tester.ensureVisible(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Petugas sudah memeriksa kendaraan dan situasi aman.',
      );
      await tester.scrollUntilVisible(
        find.text('Ambil Foto'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Simpan Tindak Lanjut'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Simpan Tindak Lanjut'));
      await tester.pumpAndSettle();
      expect(reportRepo.triageCalls, 1);

      // Admin sees badge count on Titip Rumah and approves pending request.
      await tester.tap(find.text('Titip Rumah (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Menunggu Persetujuan Pengurus'), findsOneWidget);
      await tester.tap(find.text('Setujui Pantauan'));
      await tester.pumpAndSettle();

      expect(reportRepo.reviewWatchCalls, 1);
      expect(find.text('Pos Sementara Aktif'), findsOneWidget);
      expect(find.text('Ambil Foto Pemeriksaan Rumah'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'EmptyHouseCheckinScreen enforces <= 30 m radius and submits no-QR live photo with emptyHouseWatchId',
    (tester) async {
      final watch = _watch(
        id: 'w-active',
        residentId: 'res-1',
        houseLabel: 'Blok C4 No. 12',
        residentName: 'Warga C4',
        status: EmptyHouseStatus.active,
      );
      final checkinRepo = _FakeCheckinRepository();

      // 1) Officer > 30 m away: capture button MUST be disabled.
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            forensicPhotoServiceProvider.overrideWithValue(
              _FakeForensicPhotoService(),
            ),
            liveLocationProvider.overrideWith(
              (ref) => Stream.value(
                LocationReading(
                  latitude: -6.2015,
                  longitude: 106.8168,
                  accuracyMeters: 10,
                  isMocked: false,
                  capturedAtUtc: DateTime.now().toUtc(),
                  monotonicMs: 1000,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: EmptyHouseCheckinScreen(site: _site(), watch: watch),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Mendekat hingga dalam radius 30 m'), findsOneWidget);
      final disabledBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Ambil Foto Pemeriksaan Rumah'),
      );
      expect(disabledBtn.onPressed, isNull);

      // 2) Officer within <= 30 m: capture succeeds and submits emptyHouseWatchId without QR.
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
            forensicPhotoServiceProvider.overrideWithValue(
              _FakeForensicPhotoService(),
            ),
            liveLocationProvider.overrideWith(
              (ref) => Stream.value(
                LocationReading(
                  latitude: -6.20032,
                  longitude: 106.81682,
                  accuracyMeters: 8,
                  isMocked: false,
                  capturedAtUtc: DateTime.now().toUtc(),
                  monotonicMs: 1000,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: EmptyHouseCheckinScreen(site: _site(), watch: watch),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        'Gerbang terkunci rapat dan lampu teras menyala.',
      );
      await tester.tap(find.text('Ambil Foto Pemeriksaan Rumah'));
      await tester.pumpAndSettle();

      expect(checkinRepo.lastSubmittedDraft?.emptyHouseWatchId, 'w-active');
      expect(checkinRepo.lastSubmittedDraft?.checkpointId, '');
      expect(checkinRepo.lastSubmittedDraft?.qrRawPayload, '');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PatrolMapCanvas renders Empty House pins strictly for Staff and ReportsHubScreen handles error state',
    (tester) async {
      final watch = _watch(
        id: 'w-map',
        residentId: 'res-2',
        houseLabel: 'Blok Z9 No. 99',
        residentName: 'Warga Z9',
      );
      EmptyHouseWatch? tappedWatch;
      final officerMapCtrl = MapController();
      addTearDown(officerMapCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: PatrolMapCanvas(
              siteId: 'site-1',
              role: SiteRole.officer,
              mapController: officerMapCtrl,
              initialCenter: const LatLng(-6.2003, 106.8168),
              enableTiles: false,
              checkpoints: const [],
              summaryById: const {},
              isAdminPlacing: false,
              activeEmptyHouses: [watch],
              onTapEmptyHouse: (w) => tappedWatch = w,
              onTapMap: (_) {},
              onTapCheckpoint: (_) {},
              onRecenter: () {},
              onAdminAddAction: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.home_work_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.home_work_outlined));
      await tester.pumpAndSettle();
      expect(tappedWatch?.id, 'w-map');

      // Resident MUST NEVER see Empty House pins.
      final residentMapCtrl = MapController();
      addTearDown(residentMapCtrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: PatrolMapCanvas(
              siteId: 'site-1',
              role: SiteRole.resident,
              mapController: residentMapCtrl,
              initialCenter: const LatLng(-6.2003, 106.8168),
              enableTiles: false,
              checkpoints: const [],
              summaryById: const {},
              isAdminPlacing: false,
              activeEmptyHouses: [watch],
              onTapMap: (_) {},
              onTapCheckpoint: (_) {},
              onRecenter: () {},
              onAdminAddAction: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.home_work_outlined), findsNothing);

      // Error state verification on ReportsHubScreen.
      final failingRepo = _FakeReportRepository(throwOnReports: true);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            reportRepositoryProvider.overrideWithValue(failingRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ReportsHubScreen(
                activeMembership: _membership(SiteRole.admin, 'admin-1'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gagal memuat laporan lingkungan'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PBA-T02 Poin 3: Reporter & resolution evidence photos render cached, zoom in InteractiveViewer, enforce photo on Selesai, and handle error fallback',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final report = IncidentReport(
        id: 'rep-photo-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: IncidentCategory.utilitas,
        title: 'Lampu Pos 2 Padam',
        description: 'Lampu tiang utama padam sejak sore.',
        photoPath: 'site-1/incidents/res-1/rep-photo-1.jpg',
        latitude: -6.2,
        longitude: 106.8166,
        status: IncidentStatus.open,
        createdAt: DateTime.utc(2026, 4, 21, 10),
        updatedAt: DateTime.utc(2026, 4, 21, 10),
        reporterName: 'Warga Blok B',
      );
      final reportRepo = _FakeReportRepository(initialReports: [report]);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            reportRepositoryProvider.overrideWithValue(reportRepo),
            checkinRepositoryProvider.overrideWithValue(_FakeCheckinRepository()),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            evidenceImageProviderOverride.overrideWithValue(
              (_) => MemoryImage(_kTransparentPng),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ReportsHubScreen(
                activeMembership: _membership(SiteRole.officer, 'off-1'),
                reportPhotoPicker: (_) async => '/tmp/resolution_proof.jpg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Reporter photo loads via cached provider and opens full-screen InteractiveViewer on tap.
      expect(find.byType(IncidentReportCard), findsOneWidget);
      expect(find.byType(EvidencePhotoPreview), findsOneWidget);
      expect(
        reportRepo.signedUrlCallCounts['site-1/incidents/res-1/rep-photo-1.jpg'],
        1,
      );

      await tester.tap(find.byType(EvidencePhotoPreview).first);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Foto Laporan: Lampu Pos 2 Padam'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup Pratinjau'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);

      // 2. Triage: Diproses allows saving without photo; Selesai requires photo and supports Hapus/Ganti.
      final listScrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Tindak Lanjuti'),
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Petugas sedang menuju tiang lampu untuk pengecekan.',
      );
      await tester.scrollUntilVisible(
        find.text('Simpan Tindak Lanjut'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Simpan Tindak Lanjut'));
      await tester.pumpAndSettle();
      expect(reportRepo.triageCalls, 1);

      // Re-open triage and attempt Selesai without photo -> validation error shown.
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Tindak Lanjuti'),
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Simpan Tindak Lanjut'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Simpan Tindak Lanjut'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Lampirkan foto bukti penyelesaian'),
        findsOneWidget,
      );
      expect(reportRepo.triageCalls, 1);

      // Pick photo, verify Ganti/Hapus controls, remove and re-pick, then save.
      await tester.scrollUntilVisible(
        find.text('Ambil Foto'),
        -150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      expect(find.text('Ganti Foto'), findsOneWidget);
      expect(find.text('Hapus Foto'), findsOneWidget);
      await tester.tap(find.text('Hapus Foto'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih Galeri'), findsOneWidget);
      await tester.tap(find.text('Pilih Galeri'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Simpan Tindak Lanjut'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Simpan Tindak Lanjut'));
      await tester.pumpAndSettle();

      expect(reportRepo.triageCalls, 2);
      expect(reportRepo.lastTriageSiteId, 'site-1');
      expect(reportRepo.lastTriageLocalPhotoPath, '/tmp/resolution_proof.jpg');

      // 3. Resolved card shows dedicated Bukti Penyelesaian Petugas block with WIB timestamp and zoomable photo.
      await tester.scrollUntilVisible(
        find.text('Bukti Penyelesaian Petugas'),
        200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Bukti Penyelesaian Petugas'), findsOneWidget);
      expect(find.text('Petugas: Petugas Jaga A'), findsOneWidget);
      expect(
        find.text(
          'Selesai: ${formatForensicWibDateTime(DateTime.utc(2026, 4, 21, 13))}',
        ),
        findsOneWidget,
      );
      expect(find.byType(EvidencePhotoPreview), findsNWidgets(2));
      // Reporter signed URL remained cached (1 call, not re-fetched).
      expect(
        reportRepo.signedUrlCallCounts['site-1/incidents/res-1/rep-photo-1.jpg'],
        1,
      );

      // 4. Signed URL error state shows clean error fallback without crashing.
      final brokenUrlRepo = _FakeReportRepository(
        initialReports: [report],
        throwOnSignedUrl: true,
      );
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            reportRepositoryProvider.overrideWithValue(brokenUrlRepo),
            checkinRepositoryProvider.overrideWithValue(_FakeCheckinRepository()),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ReportsHubScreen(
                activeMembership: _membership(SiteRole.resident, 'res-1'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gagal memuat foto bukti'), findsOneWidget);
      expect(find.text('Muat Ulang'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'EmptyHouseListView hides Officer photo check-in button when off-duty or shift completed, and enables it on active shift',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final nowUtc = DateTime.utc(2026, 4, 21, 18, 0);
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final activeWatch = _watch(
        id: 'w-active-gate',
        residentId: 'res-1',
        houseLabel: 'Blok D2 No. 7',
        residentName: 'Warga D2',
        status: EmptyHouseStatus.active,
      );
      final reportRepo = _FakeReportRepository(initialWatches: [activeWatch]);
      final checkinRepo = _FakeCheckinRepository();

      // 1. Off-duty Officer -> button hidden, shift-closed notice visible.
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(siteId: 'site-1', year: nowUtc.year, month: nowUtc.month),
            ).overrideWith((ref) => Stream.value(const <PatrolSchedule>[])),
            reportRepositoryProvider.overrideWithValue(reportRepo),
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: EmptyHouseListView(activeMembership: officerMembership),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Blok D2 No. 7'), findsOneWidget);
      expect(find.text('Ambil Foto Pemeriksaan Rumah'), findsNothing);
      expect(find.textContaining('di luar jam tugas shift aktif'), findsOneWidget);

      // 2. Active-shift Officer -> button visible and clickable.
      final activeShift = PatrolSchedule(
        id: 'sch-eh-active',
        siteId: 'site-1',
        officerId: 'off-1',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 4, 21),
        startsAt: nowUtc.subtract(const Duration(hours: 2)),
        endsAt: nowUtc.add(const Duration(hours: 6)),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
      );
      var checkinOpened = false;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(siteId: 'site-1', year: nowUtc.year, month: nowUtc.month),
            ).overrideWith((ref) => Stream.value([activeShift])),
            reportRepositoryProvider.overrideWithValue(reportRepo),
            checkinRepositoryProvider.overrideWithValue(checkinRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: EmptyHouseListView(
                activeMembership: officerMembership,
                onOpenOfficerCheckin: (_) async => checkinOpened = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ambil Foto Pemeriksaan Rumah'), findsOneWidget);
      await tester.tap(find.text('Ambil Foto Pemeriksaan Rumah'));
      await tester.pumpAndSettle();
      expect(checkinOpened, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
