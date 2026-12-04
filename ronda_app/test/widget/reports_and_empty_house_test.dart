import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/report_repository.dart';
import 'package:ronda_app/presentation/map/patrol_map_canvas.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';

class _FakeReportRepository implements ReportRepository {
  _FakeReportRepository({
    List<IncidentReport>? initialReports,
    List<EmptyHouseWatch>? initialWatches,
    this.throwOnReports = false,
  }) : _reports = List<IncidentReport>.from(initialReports ?? const []),
       _watches = List<EmptyHouseWatch>.from(initialWatches ?? const []);

  final List<IncidentReport> _reports;
  final List<EmptyHouseWatch> _watches;
  final bool throwOnReports;

  int submitReportCalls = 0;
  int triageCalls = 0;
  int createWatchCalls = 0;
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
    String? resolutionNote,
  }) async {
    triageCalls += 1;
    final idx = _reports.indexWhere((r) => r.id == reportId);
    final current = _reports[idx];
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
      handledBy: 'off-1',
      resolutionNote: resolutionNote,
      createdAt: current.createdAt,
      updatedAt: DateTime.utc(2026, 4, 21, 13),
      reporterName: current.reporterName,
      handledByName: 'Petugas Jaga A',
    );
    _reports[idx] = updated;
    return updated;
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
      status: EmptyHouseStatus.active,
      createdAt: DateTime.utc(2026, 4, 21, 12),
      residentName: 'Warga Blok C4',
    );
    _watches.insert(0, created);
    return created;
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

  @override
  Future<EmptyHouseWatch> reviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    String note = '',
  }) async {
    return _updateWatch(
      watchId,
      approve ? EmptyHouseStatus.active : EmptyHouseStatus.rejected,
    );
  }

  EmptyHouseWatch _updateWatch(String id, EmptyHouseStatus nextStatus) {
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
      createdAt: current.createdAt,
      residentName: current.residentName,
    );
    _watches[idx] = updated;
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
        unitAddress: 'Blok C4 No. 12',
        joinedAt: DateTime.utc(2026, 4, 1),
      ),
    );

EmptyHouseWatch _watch({
  required String id,
  required String residentId,
  required String houseLabel,
  required String residentName,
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
  status: EmptyHouseStatus.active,
  createdAt: DateTime.utc(2026, 4, 20),
  residentName: residentName,
);

void main() {
  testWidgets(
    'Resident submits non-SOS report on 390x844 Light Mode, sees strictly own Empty House watch, creates new watch, and marks returned',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ownWatch = _watch(
        id: 'w-own',
        residentId: 'res-1',
        houseLabel: 'Blok C4 No. 12',
        residentName: 'Warga C4',
      );
      final otherResidentWatch = _watch(
        id: 'w-other',
        residentId: 'res-2',
        houseLabel: 'Blok Z9 No. 99',
        residentName: 'Warga Z9',
      );
      final repo = _FakeReportRepository(
        initialWatches: [ownWatch, otherResidentWatch],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reportRepositoryProvider.overrideWithValue(repo),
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

      // Empty state on Laporan tab -> create new non-SOS report.
      expect(find.text('Belum ada laporan kejadian'), findsOneWidget);
      await tester.tap(find.text('Buat Laporan').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Judul Laporan'),
        'Lampu PJU Blok B2 padam',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Deskripsi Kejadian'),
        'Lampu jalan mati sejak pukul 19.00 WIB dekat pertigaan.',
      );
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

      expect(repo.submitReportCalls, 1);
      expect(find.text('Lampu PJU Blok B2 padam'), findsOneWidget);

      // Switch to Rumah Kosong: Resident MUST NOT see site-wide count or other resident's watch.
      expect(find.text('Rumah Kosong'), findsOneWidget);
      await tester.tap(find.text('Rumah Kosong'));
      await tester.pumpAndSettle();

      expect(find.text('Blok C4 No. 12'), findsOneWidget);
      expect(find.text('Blok Z9 No. 99'), findsNothing);

      // Mark own watch returned.
      await tester.tap(find.text('Sudah Kembali'));
      await tester.pumpAndSettle();
      expect(repo.returnedCalls, 1);
      expect(find.text('Sudah Kembali'), findsOneWidget);

      // Create another Empty House watch.
      await tester.tap(find.text('Ajukan Lapor Mudik'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kontak Darurat (WhatsApp / Telepon)'),
        '081299988877',
      );
      await tester.scrollUntilVisible(
        find.text('Simpan Lapor Mudik'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Simpan Lapor Mudik'));
      await tester.pumpAndSettle();

      expect(repo.createWatchCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Staff triages non-SOS report and sees all active site Empty House watches in Dark Mode',
    (tester) async {
      final report = IncidentReport(
        id: 'rep-open',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: IncidentCategory.lampuMati,
        title: 'Lampu Pos 3 Mati',
        description: 'Perlu penggantian bohlam di dekat Pos 3.',
        photoPath: 'site-1/rep-open.jpg',
        latitude: -6.2,
        longitude: 106.8166,
        status: IncidentStatus.open,
        createdAt: DateTime.utc(2026, 4, 21, 10),
        updatedAt: DateTime.utc(2026, 4, 21, 10),
        reporterName: 'Warga Blok A',
      );
      final w1 = _watch(
        id: 'w-1',
        residentId: 'res-1',
        houseLabel: 'Blok C4 No. 12',
        residentName: 'Warga C4',
      );
      final w2 = _watch(
        id: 'w-2',
        residentId: 'res-2',
        houseLabel: 'Blok Z9 No. 99',
        residentName: 'Warga Z9',
      );
      final repo = _FakeReportRepository(
        initialReports: [report],
        initialWatches: [w1, w2],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reportRepositoryProvider.overrideWithValue(repo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ReportsHubScreen(
                activeMembership: _membership(SiteRole.officer, 'off-1'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Officer triages incident report to Selesai.
      await tester.tap(find.text('Tindak Lanjuti'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Bohlam lampu jalan sudah diganti petugas.',
      );
      await tester.tap(find.text('Simpan Tindak Lanjut'));
      await tester.pumpAndSettle();

      expect(repo.triageCalls, 1);
      expect(
        find.text('Tindak lanjut (Petugas Jaga A): Bohlam lampu jalan sudah diganti petugas.'),
        findsOneWidget,
      );

      // Staff sees active empty house count badge and both site watches.
      await tester.tap(find.text('Rumah Kosong (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Blok C4 No. 12'), findsOneWidget);
      expect(find.text('Blok Z9 No. 99'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PatrolMapCanvas renders Empty House pins strictly for Staff (never Resident) and RoleShell mounts Laporan/Lapor',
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

      // Officer sees the Empty House priority pin.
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

      // Resident MUST NEVER see Empty House pins even if list is passed.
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

      // RoleShell mounts ReportsHubScreen cleanly on Admin Laporan tab + error state works.
      final failingRepo = _FakeReportRepository(throwOnReports: true);
      final adminMembership = _membership(SiteRole.admin, 'admin-1');
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(adminMembership),
            reportRepositoryProvider.overrideWithValue(failingRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RoleShell(role: SiteRole.admin),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laporan'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal memuat laporan kejadian'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
