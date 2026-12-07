import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/admin/site_members_settings_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/home/sos_emergency_trigger_card.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/presentation/reports/empty_house_list_view.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/schedule/handover_book_view.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

Site _site() => Site(
  id: 'site-1',
  name: 'Perumahan Cendana',
  siteType: SiteType.perumahan,
  addressSummary: 'Jl. Cendana Raya No. 1',
  inviteCode: 'CENDANA1',
  centerLat: -6.2000,
  centerLng: 106.8166,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 3,
  requireJoinApproval: true,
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
        unitAddress: 'Blok B2 No. 5',
        joinedAt: DateTime.utc(2026, 4, 2),
      ),
    );

IncidentReport _report() => IncidentReport(
  id: 'rep-1',
  siteId: 'site-1',
  reporterId: 'res-9',
  category: IncidentCategory.utilitas,
  title: 'Lampu Taman Blok B Padam',
  description: 'Gelap sejak pukul 18.30 WIB.',
  photoPath: '',
  latitude: -6.2002,
  longitude: 106.8168,
  status: IncidentStatus.open,
  isAnonymous: true,
  reporterName: 'Identitas Rahasia',
  createdAt: DateTime.utc(2026, 4, 21, 12),
  updatedAt: DateTime.utc(2026, 4, 21, 12),
);

EmptyHouseWatch _watch({
  required String id,
  required String residentId,
  required EmptyHouseStatus status,
  String houseLabel = 'Blok C3 No. 8',
}) => EmptyHouseWatch(
  id: id,
  siteId: 'site-1',
  residentId: residentId,
  houseLabel: houseLabel,
  latitude: -6.2003,
  longitude: 106.8169,
  startDate: DateTime.utc(2026, 4, 21),
  endDate: DateTime.utc(2026, 4, 26),
  emergencyContact: '081234567890',
  notes: 'Lampu teras nyala otomatis.',
  status: status,
  createdAt: DateTime.utc(2026, 4, 20),
  residentName: 'Warga C3',
);

SosEvent _sos({
  required String id,
  required String reporterId,
  SosStatus status = SosStatus.open,
  SosTier tier = SosTier.regu,
  String reporterName = 'Pelapor Wilayah',
  DateTime? acknowledgedAt,
  DateTime? onSceneAt,
  String? responderName,
  String? cancelReason,
}) => SosEvent(
  id: id,
  siteId: 'site-1',
  reporterId: reporterId,
  category: SosCategory.kebakaran,
  tier: tier,
  latitude: -6.91474,
  longitude: 107.60981,
  addressNote: 'Blok B2 No. 5',
  note: '',
  status: status,
  triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
  acknowledgedAt: acknowledgedAt,
  onSceneAt: onSceneAt,
  responderName: responderName,
  cancelReason: cancelReason,
  reporterName: reporterName,
  broadcastToResidentsAt: tier == SosTier.massal
      ? DateTime.utc(2026, 4, 21, 15, 0)
      : null,
);

class _FakeAuthRepo extends UnconfiguredAuthSiteRepository {
  _FakeAuthRepo(this._user, this._memberships, {this.siteMembers = const []});

  final AuthSessionUser _user;
  final List<SiteMembershipWithSite> _memberships;
  final List<SiteMemberDetail> siteMembers;

  @override
  AuthSessionUser? get currentUser => _user;

  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(_user);

  @override
  Future<UserProfile?> fetchMyProfile() async => UserProfile(
    id: _user.id,
    fullName: 'Pengguna Uji',
    phoneWhatsapp: '08123456789',
    createdAt: DateTime.utc(2026, 4, 1),
  );

  @override
  Future<List<SiteMembershipWithSite>> listMySites() async => _memberships;

  @override
  Stream<List<SiteMemberDetail>> watchSiteMembers(String siteId) =>
      Stream.value(siteMembers);
}

class _FakeLocationAdapter implements LocationAdapter {
  _FakeLocationAdapter(this._position);
  final Position _position;
  int getCurrentPositionCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async {
    getCurrentPositionCalls += 1;
    return _position;
  }

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      const Stream<Position>.empty();
}

class _FakeSosRepo extends UnconfiguredSosRepository {
  _FakeSosRepo({List<SosEvent>? initial})
    : _events = List<SosEvent>.from(initial ?? const <SosEvent>[]);

  final List<SosEvent> _events;
  final StreamController<List<SosEvent>> _activeController =
      StreamController<List<SosEvent>>.broadcast();
  final StreamController<List<SosEvent>> _historyController =
      StreamController<List<SosEvent>>.broadcast();

  int triggerCalls = 0;
  int acknowledgeCalls = 0;
  int markOnSceneCalls = 0;
  int cancelCalls = 0;
  SosTier? lastTier;
  double? lastLat;
  double? lastLng;
  String? lastAddressNote;

  void _emit() {
    if (!_activeController.isClosed) {
      _activeController.add(
        _events.where((e) => e.isActive).toList(growable: false),
      );
    }
    if (!_historyController.isClosed) {
      _historyController.add(List<SosEvent>.unmodifiable(_events));
    }
  }

  void dispose() {
    _activeController.close();
    _historyController.close();
  }

  @override
  Stream<List<SosEvent>> watchActiveSos(String siteId) async* {
    yield _events.where((e) => e.isActive).toList(growable: false);
    yield* _activeController.stream;
  }

  @override
  Stream<List<SosEvent>> watchSosHistory(String siteId, {int limit = 50}) async* {
    yield List<SosEvent>.unmodifiable(_events);
    yield* _historyController.stream;
  }

  @override
  Future<SosEvent> triggerSos({
    required String siteId,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    required double latitude,
    required double longitude,
    String addressNote = '',
    String note = '',
  }) async {
    triggerCalls += 1;
    lastTier = tier;
    lastLat = latitude;
    lastLng = longitude;
    lastAddressNote = addressNote;
    final created = SosEvent(
      id: 'sos-created-$triggerCalls',
      siteId: siteId,
      reporterId: 'actor-1',
      category: category,
      tier: tier,
      latitude: latitude,
      longitude: longitude,
      addressNote: addressNote,
      note: note,
      status: SosStatus.open,
      triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
      broadcastToResidentsAt: tier == SosTier.massal
          ? DateTime.utc(2026, 4, 21, 15, 0)
          : null,
    );
    _events.insert(0, created);
    _emit();
    return created;
  }

  @override
  Future<SosEvent> acknowledgeSos(String sosId) async {
    acknowledgeCalls += 1;
    final idx = _events.indexWhere((e) => e.id == sosId);
    final cur = _events[idx];
    final updated = _sos(
      id: cur.id,
      reporterId: cur.reporterId,
      status: SosStatus.acknowledged,
      tier: cur.tier,
      reporterName: cur.reporterName ?? 'Pelapor Wilayah',
      acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 1),
      responderName: 'Petugas Rekan',
    );
    _events[idx] = updated;
    _emit();
    return updated;
  }

  @override
  Future<SosEvent> markOnScene(String sosId) async {
    markOnSceneCalls += 1;
    final idx = _events.indexWhere((e) => e.id == sosId);
    final cur = _events[idx];
    final updated = _sos(
      id: cur.id,
      reporterId: cur.reporterId,
      status: SosStatus.onScene,
      tier: cur.tier,
      reporterName: cur.reporterName ?? 'Pelapor Wilayah',
      acknowledgedAt: cur.acknowledgedAt,
      onSceneAt: DateTime.utc(2026, 4, 21, 15, 2),
      responderName: cur.responderName,
    );
    _events[idx] = updated;
    _emit();
    return updated;
  }

  @override
  Future<SosEvent> cancelFalseAlarm({
    required String sosId,
    required String cancelReason,
  }) async {
    cancelCalls += 1;
    final idx = _events.indexWhere((e) => e.id == sosId);
    final cur = _events[idx];
    final updated = _sos(
      id: cur.id,
      reporterId: cur.reporterId,
      status: SosStatus.cancelledFalseAlarm,
      tier: cur.tier,
      reporterName: cur.reporterName ?? 'Pelapor Wilayah',
      cancelReason: cancelReason,
    );
    _events[idx] = updated;
    _emit();
    return updated;
  }
}

class _FakeReportRepo extends UnconfiguredReportRepository {
  _FakeReportRepo({
    List<IncidentReport>? reports,
    List<EmptyHouseWatch>? watches,
  }) : _reports = List<IncidentReport>.from(reports ?? const []),
       _watches = List<EmptyHouseWatch>.from(watches ?? const []);

  final List<IncidentReport> _reports;
  final List<EmptyHouseWatch> _watches;
  int createWatchCalls = 0;
  int reviewCalls = 0;

  @override
  Stream<List<IncidentReport>> watchIncidentReports({
    required String siteId,
    IncidentReportFilter filter = const IncidentReportFilter(),
  }) => Stream.value(List<IncidentReport>.unmodifiable(_reports));

  @override
  Stream<List<EmptyHouseWatch>> watchEmptyHouseWatches(String siteId) =>
      Stream.value(List<EmptyHouseWatch>.unmodifiable(_watches));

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
      id: 'w-new-$createWatchCalls',
      siteId: siteId,
      residentId: 'staff-1',
      houseLabel: houseLabel,
      latitude: latitude,
      longitude: longitude,
      startDate: startDate,
      endDate: endDate,
      emergencyContact: emergencyContact,
      notes: notes,
      status: EmptyHouseStatus.pendingApproval,
      createdAt: DateTime.utc(2026, 4, 21),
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
    reviewCalls += 1;
    final idx = _watches.indexWhere((w) => w.id == watchId);
    final cur = _watches[idx];
    final updated = EmptyHouseWatch(
      id: cur.id,
      siteId: cur.siteId,
      residentId: cur.residentId,
      houseLabel: cur.houseLabel,
      latitude: cur.latitude,
      longitude: cur.longitude,
      startDate: cur.startDate,
      endDate: cur.endDate,
      emergencyContact: cur.emergencyContact,
      notes: cur.notes,
      status: approve ? EmptyHouseStatus.active : EmptyHouseStatus.rejected,
      reviewNote: note,
      createdAt: cur.createdAt,
      residentName: cur.residentName,
    );
    _watches[idx] = updated;
    return updated;
  }
}

GoRouter _buildRoleRouter(SiteMembershipWithSite membership) {
  final homePath = AppRoutes.homeForRole(membership.membership.role);
  return GoRouter(
    initialLocation: homePath,
    routes: [
      GoRoute(
        path: homePath,
        builder: (_, _) => RoleShell(role: membership.membership.role),
      ),
      GoRoute(
        path: AppRoutes.reports,
        builder: (_, state) => ReportsHubScreen(
          activeMembership: membership,
          initialSection: ReportsSection.fromQuery(
            state.uri.queryParameters['tab'],
          ),
          showAppBar: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminAudit,
        builder: (_, _) =>
            AdminAuditListScreen(siteId: membership.site.id, showAppBar: true),
      ),
      GoRoute(
        path: AppRoutes.adminCompliance,
        builder: (_, _) => ComplianceDashboardScreen(
          siteId: membership.site.id,
          siteName: membership.site.name,
          showAppBar: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.adminSiteManagement,
        builder: (_, _) => SiteMembersSettingsScreen(
          activeMembership: membership,
          showAppBar: true,
        ),
      ),
      GoRoute(
        path: AppRoutes.sosDetailPattern,
        builder: (_, state) =>
            SosDetailTrackerScreen(sosId: state.pathParameters['sosId']!),
      ),
    ],
  );
}

Position _activeGpsPosition() => Position(
  latitude: -6.91474,
  longitude: 107.60981,
  timestamp: DateTime.utc(2026, 4, 21, 15, 0),
  accuracy: 7.0,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
  isMocked: false,
);

void main() {
  testWidgets(
    'Resident Home renders inline 2-Tier SOS with active GPS, real GoRouter tiles, tappable reports, and zero fake sub-view header',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final membership = _membership(SiteRole.resident, 'res-1');
      final sosRepo = _FakeSosRepo();
      addTearDown(sosRepo.dispose);
      final reportRepo = _FakeReportRepo(reports: [_report()]);
      final gpsAdapter = _FakeLocationAdapter(_activeGpsPosition());
      final router = _buildRoleRouter(membership);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _FakeAuthRepo(
                const AuthSessionUser(id: 'res-1', email: 'warga@ronda.id'),
                [membership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(membership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            reportRepositoryProvider.overrideWithValue(reportRepo),
            locationServiceProvider.overrideWithValue(
              LocationService(adapter: gpsAdapter),
            ),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const <Checkpoint>[])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Resident sees inline 2-Tier SOS card (no CompactSosEmergencyBar).
      expect(find.byType(SosEmergencyTriggerCard), findsOneWidget);
      expect(find.byType(CompactSosEmergencyBar), findsNothing);
      expect(find.text('1. Darurat Petugas Jaga'), findsOneWidget);
      expect(find.text('2. Darurat Massal Radius 200 m'), findsOneWidget);

      // Prominent entry tile: Laporan Lingkungan pushes /reports?tab=incidents (no 'Kembali ke Beranda').
      await tester.ensureVisible(find.text('Laporan Lingkungan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laporan Lingkungan'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsHubScreen), findsOneWidget);
      expect(find.text('Kembali ke Beranda'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Prominent entry tile: Titip Rumah / Mudik pushes /reports?tab=empty-house.
      await tester.ensureVisible(find.text('Titip Rumah / Mudik'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Titip Rumah / Mudik'));
      await tester.pumpAndSettle();
      expect(find.byType(EmptyHouseListView), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Recent Laporan Lingkungan card is tappable and masks anonymous identity.
      await tester.ensureVisible(find.text('Lampu Taman Blok B Padam'));
      await tester.pumpAndSettle();
      expect(find.text('Dilaporkan oleh Warga (Anonim)'), findsOneWidget);
      await tester.tap(find.text('Lampu Taman Blok B Padam'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsHubScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tapping round timeline switches to Peta tab cleanly.
      final firstRoundCard = find.textContaining('Ronde ').last;
      await tester.ensureVisible(firstRoundCard);
      await tester.pumpAndSettle();
      await tester.tap(firstRoundCard);
      await tester.pumpAndSettle();
      expect(find.byType(PatrolMapScreen), findsOneWidget);

      // Return to Beranda and trigger Tier 2 Massal SOS verifying active GPS coordinates.
      await tester.tap(find.byKey(const ValueKey<String>('dock-tab-beranda')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('2. Darurat Massal Radius 200 m'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2. Darurat Massal Radius 200 m'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('SOS DARURAT'));
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.text('SOS DARURAT')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await hold.up();
      await tester.pumpAndSettle();

      expect(gpsAdapter.getCurrentPositionCalls, greaterThanOrEqualTo(1));
      expect(sosRepo.triggerCalls, 1);
      expect(sosRepo.lastTier, SosTier.massal);
      expect(sosRepo.lastLat, closeTo(-6.91474, 1e-6));
      expect(sosRepo.lastLng, closeTo(107.60981, 1e-6));
      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);

      // Pop active tracker so its 5s polling timer cancels cleanly before teardown.
      await tester.tap(find.byTooltip('Kembali ke Beranda'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Officer Home renders CompactSosEmergencyBar -> Modal Bottom Sheet 2-Tier SOS with active GPS, Laporan & Buku Mutasi tiles',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final nowUtc = DateTime.utc(2026, 4, 21, 18, 0);
      final membership = _membership(SiteRole.officer, 'off-1');
      final activeShift = PatrolSchedule(
        id: 'sch-1',
        siteId: 'site-1',
        officerId: 'off-1',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 4, 21),
        startsAt: DateTime.utc(2026, 4, 21, 15, 0),
        endsAt: DateTime.utc(2026, 4, 21, 23, 0),
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 4, 20),
      );
      final sosRepo = _FakeSosRepo();
      addTearDown(sosRepo.dispose);
      final reportRepo = _FakeReportRepo(
        reports: [_report()],
        watches: [
          _watch(id: 'w-act', residentId: 'res-1', status: EmptyHouseStatus.active),
        ],
      );
      final gpsAdapter = _FakeLocationAdapter(_activeGpsPosition());
      final router = _buildRoleRouter(membership);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _FakeAuthRepo(
                const AuthSessionUser(id: 'off-1', email: 'petugas@ronda.id'),
                [membership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(membership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            reportRepositoryProvider.overrideWithValue(reportRepo),
            locationServiceProvider.overrideWithValue(
              LocationService(adapter: gpsAdapter),
            ),
            scheduleClockProvider.overrideWithValue(() => nowUtc),
            siteMonthSchedulesProvider(
              ScheduleMonthKey(
                siteId: 'site-1',
                year: nowUtc.year,
                month: nowUtc.month,
              ),
            ).overrideWith((ref) => Stream.value([activeShift])),
            siteHandoversProvider('site-1')
                .overrideWith((ref) => Stream.value(const <ShiftHandover>[])),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const <Checkpoint>[])),
            pendingOfflineCountProvider('site-1')
                .overrideWith((ref) => Stream.value(0)),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Compact bar replaces inline SOS card.
      expect(find.byType(CompactSosEmergencyBar), findsOneWidget);
      expect(find.byType(SosEmergencyTriggerCard), findsNothing);

      // Laporan & Titip Rumah tile pushes /reports.
      await tester.ensureVisible(find.text('Laporan & Titip Rumah'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laporan & Titip Rumah'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsHubScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Buku Mutasi tile switches to Jadwal tab directly on HandoverBookView.
      await tester.ensureVisible(find.text('Buku Mutasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buku Mutasi'));
      await tester.pumpAndSettle();
      expect(find.byType(HandoverBookView), findsOneWidget);

      // Return to Beranda -> open Compact SOS bar modal sheet -> trigger Tier 2 Massal with active GPS.
      await tester.tap(find.byKey(const ValueKey<String>('dock-tab-beranda')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Picu SOS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Picu SOS'));
      await tester.pumpAndSettle();
      expect(find.byType(SosEmergencyTriggerCard), findsOneWidget);

      await tester.tap(find.text('2. Darurat Massal Radius 200 m'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('SOS DARURAT'));
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.text('SOS DARURAT')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await hold.up();
      await tester.pumpAndSettle();

      expect(gpsAdapter.getCurrentPositionCalls, greaterThanOrEqualTo(1));
      expect(sosRepo.triggerCalls, 1);
      expect(sosRepo.lastTier, SosTier.massal);
      expect(sosRepo.lastLat, closeTo(-6.91474, 1e-6));
      expect(sosRepo.lastLng, closeTo(107.60981, 1e-6));
      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali ke Beranda'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Admin Home renders CompactSosEmergencyBar, entry cards (/admin/audit, /reports, /admin/compliance), fast-approval banner, and tappable round timeline',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final membership = _membership(SiteRole.admin, 'admin-1');
      final pendingMember = SiteMemberDetail(
        membership: SiteMembership(
          id: 'mem-p1',
          siteId: 'site-1',
          userId: 'warga-baru',
          role: SiteRole.resident,
          status: MembershipStatus.pending,
          unitAddress: 'Blok D1',
          joinedAt: DateTime.utc(2026, 4, 21),
        ),
        profile: UserProfile(
          id: 'warga-baru',
          fullName: 'Budi Santoso',
          phoneWhatsapp: '081234560000',
          createdAt: DateTime.utc(2026, 4, 1),
        ),
      );
      final pendingWatch = _watch(
        id: 'w-p1',
        residentId: 'res-2',
        status: EmptyHouseStatus.pendingApproval,
        houseLabel: 'Blok A1 No. 2',
      );
      final sosRepo = _FakeSosRepo();
      addTearDown(sosRepo.dispose);
      final reportRepo = _FakeReportRepo(
        reports: [_report()],
        watches: [pendingWatch],
      );
      final gpsAdapter = _FakeLocationAdapter(_activeGpsPosition());
      final router = _buildRoleRouter(membership);
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _FakeAuthRepo(
                const AuthSessionUser(id: 'admin-1', email: 'admin@ronda.id'),
                [membership],
                siteMembers: [pendingMember],
              ),
            ),
            activeMembershipProvider.overrideWithValue(membership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            reportRepositoryProvider.overrideWithValue(reportRepo),
            locationServiceProvider.overrideWithValue(
              LocationService(adapter: gpsAdapter),
            ),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const <Checkpoint>[])),
            auditQueueProvider(
              const AuditQueryParams(
                siteId: 'site-1',
                preset: AuditFilterPreset.flaggedReview,
              ),
            ).overrideWith((ref) async => const <PatrolCheckin>[]),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Entry cards push real routes.
      await tester.ensureVisible(find.text('Antrean Audit Pos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Antrean Audit Pos'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminAuditListScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Laporan & Titip Rumah'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laporan & Titip Rumah'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsHubScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Kepatuhan & Ekspor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kepatuhan & Ekspor'));
      await tester.pumpAndSettle();
      expect(find.byType(ComplianceDashboardScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Fast-approval banner routes to /admin/site-management and /reports?tab=empty-house.
      await tester.ensureVisible(find.text('Menunggu Persetujuan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kelola'));
      await tester.pumpAndSettle();
      expect(find.byType(SiteMembersSettingsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Titip Rumah: Blok A1 No. 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Titip Rumah: Blok A1 No. 2'));
      await tester.pumpAndSettle();
      expect(find.byType(EmptyHouseListView), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tappable Round Timeline pushes /admin/audit.
      final roundCard = find.textContaining('Ronde ').last;
      await tester.ensureVisible(roundCard);
      await tester.pumpAndSettle();
      await tester.tap(roundCard);
      await tester.pumpAndSettle();
      expect(find.byType(AdminAuditListScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Compact SOS bar opens modal sheet and fires SOS with active GPS.
      await tester.ensureVisible(find.text('Picu SOS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Picu SOS'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('SOS DARURAT'));
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.text('SOS DARURAT')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await hold.up();
      await tester.pumpAndSettle();

      expect(sosRepo.triggerCalls, 1);
      expect(sosRepo.lastLat, closeTo(-6.91474, 1e-6));
      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali ke Beranda'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cross-role parity: Officer & Admin submit personal Ajukan Titip Rumah and self-reported Staff SOS shows caller UX vs responder UX',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 1. Officer & Admin can submit personal Ajukan Titip Rumah in EmptyHouseListView.
      for (final role in [SiteRole.officer, SiteRole.admin]) {
        final reportRepo = _FakeReportRepo();
        final staffMembership = _membership(role, 'staff-1');
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              activeMembershipProvider.overrideWithValue(staffMembership),
              reportRepositoryProvider.overrideWithValue(reportRepo),
              checkinRepositoryProvider.overrideWithValue(
                const UnconfiguredCheckinRepository(),
              ),
              scheduleClockProvider.overrideWithValue(
                () => DateTime.utc(2026, 4, 21, 18),
              ),
              siteMonthSchedulesProvider(
                const ScheduleMonthKey(siteId: 'site-1', year: 2026, month: 4),
              ).overrideWith((ref) => Stream.value(const <PatrolSchedule>[])),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: EmptyHouseListView(activeMembership: staffMembership),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ajukan Titip Rumah'), findsWidgets);
        await tester.tap(find.text('Ajukan Titip Rumah').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextFormField,
            'Kontak Darurat (WhatsApp / Telepon)',
          ),
          '081277776666',
        );
        await tester.scrollUntilVisible(
          find.text('Kirim Pengajuan Titip Rumah'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Kirim Pengajuan Titip Rumah'));
        await tester.pumpAndSettle();
        expect(reportRepo.createWatchCalls, 1);
      }

      // 2. Self-reported Staff SOS caller UX: waiting status + Batalkan (Salah Pencet), NO primary responder buttons.
      final selfSos = _sos(id: 'sos-self', reporterId: 'off-1', reporterName: 'Petugas A');
      final selfSosRepo = _FakeSosRepo(initial: [selfSos]);
      addTearDown(selfSosRepo.dispose);
      final selfOfficer = _membership(SiteRole.officer, 'off-1');

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _FakeAuthRepo(
                const AuthSessionUser(id: 'off-1', email: 'off1@ronda.id'),
                [selfOfficer],
              ),
            ),
            activeMembershipProvider.overrideWithValue(selfOfficer),
            sosRepositoryProvider.overrideWithValue(selfSosRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SosDetailTrackerScreen(sosId: 'sos-self'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selfScroll = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Batalkan (Salah Pencet)'),
        200,
        scrollable: selfScroll,
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sinyal darurat Anda telah dikirim'),
        findsOneWidget,
      );
      expect(find.text('Batalkan (Salah Pencet)'), findsOneWidget);
      expect(find.text('Tanggapi & Menuju Lokasi'), findsNothing);
      expect(find.text('Tandai Saya Sudah di Lokasi'), findsNothing);
      expect(find.text('Selesaikan SOS'), findsNothing);

      // 3. Fellow Officer viewing the same SOS gets responder controls (Tanggapi -> Di Lokasi) without Batalkan (Salah Pencet).
      final fellowOfficer = _membership(SiteRole.officer, 'off-2');
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _FakeAuthRepo(
                const AuthSessionUser(id: 'off-2', email: 'off2@ronda.id'),
                [fellowOfficer],
              ),
            ),
            activeMembershipProvider.overrideWithValue(fellowOfficer),
            sosRepositoryProvider.overrideWithValue(selfSosRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SosDetailTrackerScreen(sosId: 'sos-self'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fellowScroll = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Tanggapi & Menuju Lokasi'),
        200,
        scrollable: fellowScroll,
      );
      await tester.pumpAndSettle();
      expect(find.text('Batalkan (Salah Pencet)'), findsNothing);
      expect(find.text('Tanggapi & Menuju Lokasi'), findsOneWidget);
      expect(find.text('Siarkan ke Warga 200 m'), findsOneWidget);

      await tester.tap(find.text('Tanggapi & Menuju Lokasi'));
      await tester.pumpAndSettle();
      expect(selfSosRepo.acknowledgeCalls, 1);
      expect(find.text('Tandai Saya Sudah di Lokasi'), findsOneWidget);

      // Cancel SOS cleanly to stop active tracker polling timer before teardown.
      await selfSosRepo.cancelFalseAlarm(sosId: 'sos-self', cancelReason: 'Selesai uji');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
