import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/repositories/sos_repository.dart';
import 'package:ronda_app/presentation/home/base_warga_emergency_section.dart';
import 'package:ronda_app/presentation/home/officer_shift_status_card.dart';
import 'package:ronda_app/presentation/home/shared_timeline_home_screen.dart';
import 'package:ronda_app/presentation/home/timeline_role_sections.dart';
import 'package:ronda_app/presentation/reports/empty_house_list_view.dart';
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

class _TestSosRepository implements SosRepository {
  _TestSosRepository({required this.reporterId});

  final String reporterId;
  final List<SosEvent> _events = <SosEvent>[];
  int triggerCalls = 0;
  SosTier? lastTier;
  SosCategory? lastCategory;
  double? lastLatitude;
  double? lastLongitude;
  String? lastAddressNote;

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
    lastCategory = category;
    lastLatitude = latitude;
    lastLongitude = longitude;
    lastAddressNote = addressNote;
    final created = SosEvent(
      id: 'sos-role-$triggerCalls',
      siteId: siteId,
      reporterId: reporterId,
      category: category,
      tier: tier,
      broadcastRadiusMeters: 200,
      broadcastToResidentsAt:
          tier == SosTier.massal ? DateTime.utc(2026, 4, 21, 15, 0) : null,
      latitude: latitude,
      longitude: longitude,
      addressNote: addressNote,
      note: note,
      status: SosStatus.open,
      triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
      reporterName: 'Anggota Wilayah',
    );
    _events.insert(0, created);
    return created;
  }

  @override
  Future<SosEvent> triggerNearbySos({
    required double latitude,
    required double longitude,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    String addressNote = '',
    String note = '',
  }) => triggerSos(
    siteId: 'site-1',
    category: category,
    tier: tier,
    latitude: latitude,
    longitude: longitude,
    addressNote: addressNote,
    note: note,
  );

  @override
  Future<SosEvent> broadcastSosToResidents({
    required String sosId,
    int radiusMeters = 200,
  }) => Future.error(UnimplementedError());

  @override
  Stream<List<SosEvent>> watchActiveSos(String siteId) => Stream.value(
    _events.where((e) => e.siteId == siteId && e.isActive).toList(),
  );

  @override
  Stream<List<SosEvent>> watchSosHistory(String siteId, {int limit = 50}) =>
      Stream.value(_events.where((e) => e.siteId == siteId).toList());

  @override
  Future<SosEvent> acknowledgeSos(String sosId) =>
      Future.error(UnimplementedError());

  @override
  Future<SosEvent> markOnScene(String sosId) =>
      Future.error(UnimplementedError());

  @override
  Future<SosEvent> resolveSos({
    required String sosId,
    required String resolutionNote,
    String? localPhotoPath,
    Uint8List? resolutionPhotoBytes,
  }) => Future.error(UnimplementedError());

  @override
  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) async => 'https://signed.example.test/$storagePath';

  @override
  Future<SosEvent> cancelFalseAlarm({
    required String sosId,
    required String cancelReason,
  }) => Future.error(UnimplementedError());

  @override
  Future<void> registerDeviceFcmToken({
    required String fcmToken,
    required DevicePlatform platform,
  }) async {}

  @override
  Future<void> removeDeviceFcmToken(String fcmToken) async {}
}

Site _testSite() => Site(
  id: 'site-1',
  name: 'Cluster Melati RT 04',
  siteType: SiteType.perumahan,
  addressSummary: 'Jl. Melati No. 4',
  inviteCode: 'MLT04A',
  requireJoinApproval: true,
  centerLat: -6.2,
  centerLng: 106.8166,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 5,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 4, 1),
);

SiteMembershipWithSite _membership(SiteRole role, String userId) =>
    SiteMembershipWithSite(
      membership: SiteMembership(
        id: 'mem-$userId',
        siteId: 'site-1',
        userId: userId,
        role: role,
        status: MembershipStatus.active,
        unitAddress: 'Blok B2 No. 7',
        joinedAt: DateTime.utc(2026, 4, 1),
      ),
      site: _testSite(),
    );

Checkpoint _sampleCheckpoint() => Checkpoint(
  id: 'cp-1',
  siteId: 'site-1',
  code: 'POS-01',
  name: 'Gerbang Utama',
  description: '',
  latitude: -6.2,
  longitude: 106.8166,
  radiusMeters: 30,
  sortOrder: 1,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 4, 1),
);

EmptyHouseWatch _ownWatch(String userId) => EmptyHouseWatch(
  id: 'w-$userId',
  siteId: 'site-1',
  residentId: userId,
  houseLabel: 'Blok B2 No. 7',
  latitude: -6.2,
  longitude: 106.8166,
  startDate: DateTime.utc(2026, 4, 21),
  endDate: DateTime.utc(2026, 4, 26),
  emergencyContact: '081234567890',
  notes: 'Lampu teras nyala otomatis.',
  status: EmptyHouseStatus.active,
  createdAt: DateTime.utc(2026, 4, 20),
  residentName: 'Anggota Wilayah',
);

PatrolSchedule _activeOfficerShift(String officerId) => PatrolSchedule(
  id: 'sch-active-$officerId',
  siteId: 'site-1',
  officerId: officerId,
  shiftName: 'Shift Siang',
  shiftDate: DateTime.utc(2026, 4, 21),
  startsAt: DateTime.utc(2026, 4, 21, 12, 0),
  endsAt: DateTime.utc(2026, 4, 21, 18, 0),
  status: ScheduleStatus.scheduled,
  createdAt: DateTime.utc(2026, 4, 1),
  officerName: 'Petugas Jaga',
);

void main() {
  testWidgets(
    'SharedTimelineHomeScreen renders 2-Tier SOS and Base Warga actions for resident, officer, and admin while preserving role panels',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final cases = <(SiteRole, String, ThemeData)>[
        (SiteRole.resident, 'res-1', AppTheme.light()),
        (SiteRole.officer, 'off-1', AppTheme.dark()),
        (SiteRole.admin, 'admin-1', AppTheme.light()),
      ];

      for (final (role, userId, theme) in cases) {
        final membership = _membership(role, userId);
        final sosRepo = _TestSosRepository(reporterId: userId);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              activeMembershipProvider.overrideWithValue(membership),
              sosRepositoryProvider.overrideWithValue(sosRepo),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((_) => Stream.value([_sampleCheckpoint()])),
              emptyHouseWatchesProvider('site-1')
                  .overrideWith((_) => Stream.value([_ownWatch(userId)])),
              incidentReportsProvider(const ReportQueryKey(siteId: 'site-1'))
                  .overrideWith((_) => Stream.value(const <IncidentReport>[])),
              sitePatrolSummaryProvider('site-1').overrideWith(
                (_) async => const <String, CheckpointPatrolSummary>{},
              ),
              if (role == SiteRole.officer)
                officerShiftGateProvider('site-1').overrideWithValue(
                  OfficerShiftGateState(
                    activeShift: _activeOfficerShift(userId),
                  ),
                ),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              theme: theme,
              home: Scaffold(
                body: SharedTimelineHomeScreen(
                  activeMembership: membership,
                  nowProvider: () => DateTime.utc(2026, 4, 21, 14, 0),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (role == SiteRole.admin) {
          expect(find.byType(AdminAuditTimelineSection), findsOneWidget);
        } else if (role == SiteRole.officer) {
          expect(find.byType(OfficerChecklistTimelineSection), findsOneWidget);
        } else {
          expect(find.byType(ResidentAggregateTimelineSection), findsOneWidget);
        }

        final homeScrollable = find
            .descendant(
              of: find.byType(SharedTimelineHomeScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('+ Buat Laporan'),
          240,
          scrollable: homeScrollable,
        );
        await tester.pumpAndSettle();

        expect(find.byType(BaseWargaEmergencySection), findsOneWidget);
        expect(find.byType(SosHoldButton), findsOneWidget);
        expect(find.text('1. Darurat Petugas Jaga'), findsOneWidget);
        expect(find.text('2. Darurat Massal Radius 200 m'), findsOneWidget);
        expect(find.text('+ Buat Laporan'), findsOneWidget);
        expect(find.text('Titip Rumah'), findsOneWidget);
        expect(find.text('Titip Rumah Saya: Blok B2 No. 7'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: role.name);
      }
    },
  );

  testWidgets(
    'Officer and Admin can hold 2-Tier SosHoldButton for 3s to trigger SOS with selected tier and open tracker',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final roleCases = <(SiteRole, String, SosTier, String)>[
        (
          SiteRole.officer,
          'off-1',
          SosTier.massal,
          '2. Darurat Massal Radius 200 m',
        ),
        (
          SiteRole.admin,
          'admin-1',
          SosTier.regu,
          '1. Darurat Petugas Jaga',
        ),
      ];

      for (final (role, userId, expectedTier, tierLabel) in roleCases) {
        final membership = _membership(role, userId);
        final sosRepo = _TestSosRepository(reporterId: userId);
        final router = GoRouter(
          initialLocation: AppRoutes.homeForRole(role),
          routes: [
            GoRoute(
              path: AppRoutes.homeForRole(role),
              builder: (_, _) => Scaffold(
                body: SharedTimelineHomeScreen(
                  activeMembership: membership,
                  nowProvider: () => DateTime.utc(2026, 4, 21, 14, 0),
                ),
              ),
            ),
            GoRoute(
              path: AppRoutes.sosDetailPattern,
              builder: (_, state) =>
                  SosDetailTrackerScreen(sosId: state.pathParameters['sosId']!),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              activeMembershipProvider.overrideWithValue(membership),
              sosRepositoryProvider.overrideWithValue(sosRepo),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((_) => Stream.value([_sampleCheckpoint()])),
              emptyHouseWatchesProvider('site-1')
                  .overrideWith((_) => Stream.value(const <EmptyHouseWatch>[])),
              incidentReportsProvider(const ReportQueryKey(siteId: 'site-1'))
                  .overrideWith((_) => Stream.value(const <IncidentReport>[])),
              if (role == SiteRole.officer)
                officerShiftGateProvider('site-1').overrideWithValue(
                  OfficerShiftGateState(
                    activeShift: _activeOfficerShift(userId),
                  ),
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

        final homeScrollable = find
            .descendant(
              of: find.byType(SharedTimelineHomeScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text(tierLabel),
          220,
          scrollable: homeScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(tierLabel));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text(
            'Ketukan singkat tidak akan memicu alarm. Tahan 3 detik saat kondisi darurat.',
          ),
          220,
          scrollable: homeScrollable,
        );
        await tester.pumpAndSettle();

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('SOS DARURAT')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 3100));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(sosRepo.triggerCalls, 1, reason: role.name);
        expect(sosRepo.lastTier, expectedTier, reason: role.name);
        expect(find.byType(SosDetailTrackerScreen), findsOneWidget);
        final trackerScrollable = find
            .descendant(
              of: find.byType(SosDetailTrackerScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text(
            'Sinyal darurat Anda telah dikirim ke rekan petugas jaga dan pengurus wilayah.',
          ),
          180,
          scrollable: trackerScrollable,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Sinyal darurat Anda telah dikirim ke rekan petugas jaga dan pengurus wilayah.',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: role.name);
      }
    },
  );

  testWidgets(
    'EmptyHouseListView exposes Ajukan Titip Rumah action for Officer and Admin alongside staff filters',
    (tester) async {
      for (final (role, userId) in <(SiteRole, String)>[
        (SiteRole.officer, 'off-1'),
        (SiteRole.admin, 'admin-1'),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              emptyHouseWatchesProvider('site-1')
                  .overrideWith((_) => Stream.value(const <EmptyHouseWatch>[])),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: EmptyHouseListView(
                  activeMembership: _membership(role, userId),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ajukan Titip Rumah'), findsOneWidget, reason: role.name);
        expect(find.text('Perlu Persetujuan'), findsOneWidget, reason: role.name);
        expect(find.text('Pantauan Aktif'), findsOneWidget, reason: role.name);
        expect(tester.takeException(), isNull, reason: role.name);
      }
    },
  );

  testWidgets(
    'Off-duty Officer renders OfficerOffDutyStatusCard and hides patrol check-in while keeping BaseWargaEmergencySection accessible',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final membership = _membership(SiteRole.officer, 'off-1');
      final sosRepo = _TestSosRepository(reporterId: 'off-1');
      final router = GoRouter(
        initialLocation: AppRoutes.officerHome,
        routes: [
          GoRoute(
            path: AppRoutes.officerHome,
            builder: (_, _) => Scaffold(
              body: SharedTimelineHomeScreen(
                activeMembership: membership,
                nowProvider: () => DateTime.utc(2026, 4, 21, 14, 0),
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.sosDetailPattern,
            builder: (_, state) =>
                SosDetailTrackerScreen(sosId: state.pathParameters['sosId']!),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(membership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            officerShiftGateProvider('site-1').overrideWithValue(
              const OfficerShiftGateState(),
            ),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((_) => Stream.value([_sampleCheckpoint()])),
            emptyHouseWatchesProvider('site-1')
                .overrideWith((_) => Stream.value(const <EmptyHouseWatch>[])),
            incidentReportsProvider(const ReportQueryKey(siteId: 'site-1'))
                .overrideWith((_) => Stream.value(const <IncidentReport>[])),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfficerOffDutyStatusCard), findsOneWidget);
      expect(find.text('Di Luar Jam Tugas Shift'), findsOneWidget);
      expect(find.byType(OfficerChecklistTimelineSection), findsNothing);
      expect(find.text('Pindai Pos Terdekat'), findsNothing);

      final homeScrollable = find
          .descendant(
            of: find.byType(SharedTimelineHomeScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('+ Buat Laporan'),
        220,
        scrollable: homeScrollable,
      );
      await tester.pumpAndSettle();

      expect(find.byType(BaseWargaEmergencySection), findsOneWidget);
      expect(find.byType(SosHoldButton), findsOneWidget);
      expect(find.text('+ Buat Laporan'), findsOneWidget);
      expect(find.text('Titip Rumah'), findsOneWidget);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('SOS DARURAT')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(sosRepo.triggerCalls, 1);
      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BaseWargaEmergencySection acquires active GPS coordinates for Resident, Officer, and Admin without prior Peta tab mount',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const expectedLat = -6.91474;
      const expectedLng = 107.60981;
      final gpsPosition = Position(
        latitude: expectedLat,
        longitude: expectedLng,
        timestamp: DateTime.utc(2026, 4, 21, 14, 0),
        accuracy: 6.5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
        isMocked: false,
      );

      final roleCases = <(SiteRole, String)>[
        (SiteRole.resident, 'res-1'),
        (SiteRole.officer, 'off-1'),
        (SiteRole.admin, 'admin-1'),
      ];

      for (final (role, userId) in roleCases) {
        final membership = _membership(role, userId);
        final sosRepo = _TestSosRepository(reporterId: userId);
        final locationAdapter = _TestRoleSosLocationAdapter(
          serviceEnabled: true,
          permission: LocationPermission.denied,
          requestedPermission: LocationPermission.whileInUse,
          positionToReturn: gpsPosition,
        );
        final router = GoRouter(
          initialLocation: AppRoutes.homeForRole(role),
          routes: [
            GoRoute(
              path: AppRoutes.homeForRole(role),
              builder: (_, _) => Scaffold(
                body: SharedTimelineHomeScreen(
                  activeMembership: membership,
                  nowProvider: () => DateTime.utc(2026, 4, 21, 14, 0),
                ),
              ),
            ),
            GoRoute(
              path: AppRoutes.sosDetailPattern,
              builder: (_, state) =>
                  SosDetailTrackerScreen(sosId: state.pathParameters['sosId']!),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              activeMembershipProvider.overrideWithValue(membership),
              sosRepositoryProvider.overrideWithValue(sosRepo),
              locationServiceProvider.overrideWithValue(
                LocationService(adapter: locationAdapter),
              ),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((_) => Stream.value([_sampleCheckpoint()])),
              emptyHouseWatchesProvider('site-1')
                  .overrideWith((_) => Stream.value(const <EmptyHouseWatch>[])),
              incidentReportsProvider(const ReportQueryKey(siteId: 'site-1'))
                  .overrideWith((_) => Stream.value(const <IncidentReport>[])),
              sitePatrolSummaryProvider('site-1').overrideWith(
                (_) async => const <String, CheckpointPatrolSummary>{},
              ),
              if (role == SiteRole.officer)
                officerShiftGateProvider('site-1').overrideWithValue(
                  OfficerShiftGateState(
                    activeShift: _activeOfficerShift(userId),
                  ),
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

        final homeScrollable = find
            .descendant(
              of: find.byType(SharedTimelineHomeScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('SOS DARURAT'),
          240,
          scrollable: homeScrollable,
        );
        await tester.ensureVisible(find.text('SOS DARURAT'));
        await tester.pumpAndSettle();

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('SOS DARURAT')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 3100));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(locationAdapter.requestPermissionCalls, 1, reason: role.name);
        expect(
          locationAdapter.getCurrentPositionCalls,
          greaterThanOrEqualTo(1),
          reason: role.name,
        );
        expect(sosRepo.triggerCalls, 1, reason: role.name);
        expect(
          sosRepo.lastLatitude,
          closeTo(expectedLat, 1e-6),
          reason: role.name,
        );
        expect(
          sosRepo.lastLongitude,
          closeTo(expectedLng, 1e-6),
          reason: role.name,
        );
        expect(
          sosRepo.lastLatitude,
          isNot(closeTo(_testSite().centerLat, 1e-3)),
          reason: role.name,
        );
        expect(sosRepo.lastAddressNote, 'Blok B2 No. 7', reason: role.name);
        expect(find.byType(SosDetailTrackerScreen), findsOneWidget);
        expect(tester.takeException(), isNull, reason: role.name);
      }
    },
  );
}

class _TestRoleSosLocationAdapter implements LocationAdapter {
  _TestRoleSosLocationAdapter({
    required this.serviceEnabled,
    required this.permission,
    required this.requestedPermission,
    this.positionToReturn,
  });

  bool serviceEnabled;
  LocationPermission permission;
  LocationPermission requestedPermission;
  Position? positionToReturn;
  int requestPermissionCalls = 0;
  int getCurrentPositionCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requestPermissionCalls += 1;
    permission = requestedPermission;
    return permission;
  }

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async {
    getCurrentPositionCalls += 1;
    if (!serviceEnabled || positionToReturn == null) {
      throw const LocationServiceDisabledException();
    }
    return positionToReturn!;
  }

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      const Stream<Position>.empty();
}
