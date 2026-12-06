import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/data/services/push_notification_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/repositories/auth_site_repository.dart';
import 'package:ronda_app/domain/repositories/sos_repository.dart';
import 'package:ronda_app/presentation/home/shared_timeline_home_screen.dart';
import 'package:ronda_app/presentation/map/patrol_map_canvas.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/shared/evidence_photo_viewer.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/presentation/shared/v3_ambient_hero_card.dart';
import 'package:ronda_app/presentation/sos/active_sos_banner.dart';
import 'package:ronda_app/presentation/sos/officer_sos_profile_tab.dart';
import 'package:ronda_app/presentation/sos/resident_home_sos_screen.dart';
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/presentation/sos/sos_history_list_view.dart';
import 'package:ronda_app/presentation/sos/sos_hold_button.dart';
import 'package:ronda_app/presentation/sos/sos_tracker_map_card.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

final Uint8List _kTestPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeSosRepository implements SosRepository {
  _FakeSosRepository({
    List<SosEvent>? initialEvents,
    this.currentUserReader,
  }) : _events = List<SosEvent>.from(initialEvents ?? const <SosEvent>[]);

  final List<SosEvent> _events;
  final AuthSessionUser? Function()? currentUserReader;
  int triggerCalls = 0;
  SosTier? lastTriggeredTier;
  double? lastTriggeredLatitude;
  double? lastTriggeredLongitude;
  String? lastTriggeredAddressNote;
  int broadcastCalls = 0;
  int ackCalls = 0;
  int onSceneCalls = 0;
  int resolveCalls = 0;
  String? lastResolvedPhotoPath;
  Uint8List? lastResolvedPhotoBytes;
  int signedUrlCalls = 0;
  int cancelCalls = 0;
  int watchActiveCalls = 0;
  int watchHistoryCalls = 0;
  final List<({String? userId, String token, DevicePlatform platform})>
  registeredTokens =
      <({String? userId, String token, DevicePlatform platform})>[];
  final List<({String? userId, String token})> removedTokens =
      <({String? userId, String token})>[];

  void setEvents(List<SosEvent> next) {
    _events
      ..clear()
      ..addAll(next);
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
    lastTriggeredTier = tier;
    lastTriggeredLatitude = latitude;
    lastTriggeredLongitude = longitude;
    lastTriggeredAddressNote = addressNote;
    final created = SosEvent(
      id: 'sos-new-$triggerCalls',
      siteId: siteId,
      reporterId: 'res-1',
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
      reporterName: 'Warga Blok C4',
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
  }) async {
    broadcastCalls += 1;
    return _update(
      sosId,
      (e) => SosEvent(
        id: e.id,
        siteId: e.siteId,
        reporterId: e.reporterId,
        category: e.category,
        tier: SosTier.massal,
        broadcastRadiusMeters: radiusMeters,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 1),
        latitude: e.latitude,
        longitude: e.longitude,
        addressNote: e.addressNote,
        note: e.note,
        status: e.status,
        triggeredAt: e.triggeredAt,
        escalatedAt: e.escalatedAt,
        responderId: e.responderId,
        acknowledgedAt: e.acknowledgedAt,
        onSceneAt: e.onSceneAt,
        resolvedAt: e.resolvedAt,
        resolutionNote: e.resolutionNote,
        resolutionPhotoPath: e.resolutionPhotoPath,
        cancelReason: e.cancelReason,
        reporterName: e.reporterName,
        responderName: e.responderName,
      ),
    );
  }

  @override
  Stream<List<SosEvent>> watchActiveSos(String siteId) {
    watchActiveCalls += 1;
    return Stream.value(
      _events.where((e) => e.siteId == siteId && e.isActive).toList(),
    );
  }

  @override
  Stream<List<SosEvent>> watchSosHistory(String siteId, {int limit = 50}) {
    watchHistoryCalls += 1;
    return Stream.value(_events.where((e) => e.siteId == siteId).toList());
  }

  @override
  Future<SosEvent> acknowledgeSos(String sosId) async {
    ackCalls += 1;
    return _update(
      sosId,
      (e) => SosEvent(
        id: e.id,
        siteId: e.siteId,
        reporterId: e.reporterId,
        category: e.category,
        tier: e.tier,
        broadcastRadiusMeters: e.broadcastRadiusMeters,
        broadcastToResidentsAt: e.broadcastToResidentsAt,
        latitude: e.latitude,
        longitude: e.longitude,
        addressNote: e.addressNote,
        note: e.note,
        status: SosStatus.acknowledged,
        triggeredAt: e.triggeredAt,
        escalatedAt: e.escalatedAt,
        responderId: 'off-1',
        acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 1),
        reporterName: e.reporterName,
        responderName: 'Petugas Jaga A',
      ),
    );
  }

  @override
  Future<SosEvent> markOnScene(String sosId) async {
    onSceneCalls += 1;
    return _update(
      sosId,
      (e) => SosEvent(
        id: e.id,
        siteId: e.siteId,
        reporterId: e.reporterId,
        category: e.category,
        tier: e.tier,
        broadcastRadiusMeters: e.broadcastRadiusMeters,
        broadcastToResidentsAt: e.broadcastToResidentsAt,
        latitude: e.latitude,
        longitude: e.longitude,
        addressNote: e.addressNote,
        note: e.note,
        status: SosStatus.onScene,
        triggeredAt: e.triggeredAt,
        escalatedAt: e.escalatedAt,
        responderId: e.responderId ?? 'off-1',
        acknowledgedAt: e.acknowledgedAt ?? DateTime.utc(2026, 4, 21, 15, 1),
        onSceneAt: DateTime.utc(2026, 4, 21, 15, 3),
        reporterName: e.reporterName,
        responderName: e.responderName ?? 'Petugas Jaga A',
      ),
    );
  }

  @override
  Future<SosEvent> resolveSos({
    required String sosId,
    required String resolutionNote,
    String? localPhotoPath,
    Uint8List? resolutionPhotoBytes,
  }) async {
    resolveCalls += 1;
    lastResolvedPhotoPath = localPhotoPath;
    lastResolvedPhotoBytes = resolutionPhotoBytes;
    final hasPhoto =
        (resolutionPhotoBytes != null && resolutionPhotoBytes.isNotEmpty) ||
        (localPhotoPath != null && localPhotoPath.trim().isNotEmpty);
    return _update(
      sosId,
      (e) => SosEvent(
        id: e.id,
        siteId: e.siteId,
        reporterId: e.reporterId,
        category: e.category,
        tier: e.tier,
        broadcastRadiusMeters: e.broadcastRadiusMeters,
        broadcastToResidentsAt: e.broadcastToResidentsAt,
        latitude: e.latitude,
        longitude: e.longitude,
        addressNote: e.addressNote,
        note: e.note,
        status: SosStatus.resolved,
        triggeredAt: e.triggeredAt,
        escalatedAt: e.escalatedAt,
        responderId: e.responderId ?? 'off-1',
        acknowledgedAt: e.acknowledgedAt,
        onSceneAt: e.onSceneAt,
        resolvedAt: DateTime.utc(2026, 4, 21, 15, 10),
        resolutionNote: resolutionNote,
        resolutionPhotoPath: hasPhoto
            ? '${e.siteId}/sos/off-1/resolved_${e.id}.jpg'
            : e.resolutionPhotoPath,
        reporterName: e.reporterName,
        responderName: e.responderName ?? 'Petugas Jaga A',
      ),
    );
  }

  @override
  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) async {
    signedUrlCalls += 1;
    return 'https://signed.example.test/$storagePath';
  }

  @override
  Future<SosEvent> cancelFalseAlarm({
    required String sosId,
    required String cancelReason,
  }) async {
    cancelCalls += 1;
    return _update(
      sosId,
      (e) => SosEvent(
        id: e.id,
        siteId: e.siteId,
        reporterId: e.reporterId,
        category: e.category,
        tier: e.tier,
        broadcastRadiusMeters: e.broadcastRadiusMeters,
        broadcastToResidentsAt: e.broadcastToResidentsAt,
        latitude: e.latitude,
        longitude: e.longitude,
        addressNote: e.addressNote,
        note: e.note,
        status: SosStatus.cancelledFalseAlarm,
        triggeredAt: e.triggeredAt,
        resolvedAt: DateTime.utc(2026, 4, 21, 15, 2),
        cancelReason: cancelReason,
        reporterName: e.reporterName,
      ),
    );
  }

  SosEvent _update(String id, SosEvent Function(SosEvent) fn) {
    final idx = _events.indexWhere((e) => e.id == id);
    final updated = fn(_events[idx]);
    _events[idx] = updated;
    return updated;
  }

  @override
  Future<void> registerDeviceFcmToken({
    required String fcmToken,
    required DevicePlatform platform,
  }) async {
    if (currentUserReader != null) {
      final user = currentUserReader!();
      if (user == null) {
        throw const AuthFailure(
          message: 'Silakan masuk terlebih dahulu.',
          code: 'AUTH_REQUIRED',
        );
      }
      registeredTokens.add((
        userId: user.id,
        token: fcmToken,
        platform: platform,
      ));
      return;
    }
    registeredTokens.add((userId: null, token: fcmToken, platform: platform));
  }

  @override
  Future<void> removeDeviceFcmToken(String fcmToken) async {
    removedTokens.add((
      userId: currentUserReader?.call()?.id,
      token: fcmToken,
    ));
  }
}

class _StubAuthSiteRepo implements AuthSiteRepository {
  const _StubAuthSiteRepo(this.user, this.sites);

  final AuthSessionUser user;
  final List<SiteMembershipWithSite> sites;

  @override
  AuthSessionUser? get currentUser => user;

  @override
  Stream<AuthSessionUser?> watchAuthState() => Stream.value(user);

  @override
  Future<List<SiteMembershipWithSite>> listMySites() async => sites;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
        unitAddress: 'Blok C4',
        joinedAt: DateTime.utc(2026, 4, 1),
      ),
    );

SosEvent _activeSos() => SosEvent(
  id: 'sos-42',
  siteId: 'site-1',
  reporterId: 'res-1',
  category: SosCategory.kebakaran,
  tier: SosTier.regu,
  broadcastRadiusMeters: 200,
  latitude: -6.2005,
  longitude: 106.8171,
  addressNote: 'Blok C4 No. 12',
  note: 'Asap tebal dari gardu samping rumah.',
  status: SosStatus.open,
  triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
  reporterName: 'Warga Blok C4',
);

double _relativeLuminance(Color color) {
  double linearize(double channel) => channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);
}

double _contrastRatio(Color foreground, Color background) {
  final l1 = _relativeLuminance(foreground);
  final l2 = _relativeLuminance(background);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

void main() {
  test(
    'PushNotificationService channel config, deep-link parsing, and headless init safety',
    () async {
      final channel = PushNotificationService.buildSosAndroidChannel();
      expect(channel.id, Env.sosNotificationChannelId);
      expect(channel.importance, Importance.max);
      expect(channel.playSound, isTrue);
      expect(channel.audioAttributesUsage, AudioAttributesUsage.alarm);

      expect(resolveSosRouteFromData({'sos_id': 'sos-42'}), '/sos/sos-42');
      expect(resolveSosRouteFromData({'sos_id': '  '}), isNull);
      expect(resolveSosRouteFromPayload('sos-42'), '/sos/sos-42');
      expect(resolveSosRouteFromPayload('/sos/sos-42'), '/sos/sos-42');
      expect(resolveSosRouteFromPayload(null), isNull);

      final service = PushNotificationService();
      final ready = await service.initialize(
        sosRepository: const UnconfiguredSosRepository(),
        onOpenSosRoute: (_) {},
      );
      expect(ready, isFalse);
      await service.dispose();
    },
  );

  testWidgets(
    'V3 2-Tier SosHoldButton selects Tier 2 Massal, ignores short taps (< 3s), and activates only after 3s hold',
    (tester) async {
      var activations = 0;
      var selectedCategory = SosCategory.darurat;
      var selectedTier = SosTier.regu;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, setState) => SosHoldButton(
                  selectedCategory: selectedCategory,
                  onCategoryChanged: (c) =>
                      setState(() => selectedCategory = c),
                  selectedTier: selectedTier,
                  onTierChanged: (t) => setState(() => selectedTier = t),
                  showTierSelector: true,
                  onActivated: () => activations += 1,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('1. Darurat Petugas Jaga'), findsOneWidget);
      expect(find.text('2. Darurat Massal Radius 200 m'), findsOneWidget);

      await tester.tap(find.text('2. Darurat Massal Radius 200 m'));
      await tester.pumpAndSettle();
      expect(selectedTier, SosTier.massal);

      await tester.tap(find.text('Kebakaran'));
      await tester.pumpAndSettle();
      expect(selectedCategory, SosCategory.kebakaran);

      // Short tap (1.5 seconds < 3 seconds) MUST NOT activate SOS.
      final center = tester.getCenter(find.text('SOS DARURAT'));
      final shortGesture = await tester.startGesture(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      await shortGesture.up();
      await tester.pumpAndSettle();
      expect(activations, 0);
      expect(
        find.text(
          'Tahan penuh selama 3 detik tanpa dilepas agar alarm SOS terkirim.',
        ),
        findsOneWidget,
      );

      // Full 3-second hold activates SOS exactly once.
      final fullGesture = await tester.startGesture(center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await fullGesture.up();
      await tester.pumpAndSettle();
      expect(activations, 1);
    },
  );

  testWidgets(
    'Unregistered ResidentHomeSosScreen outside 1 km shows 110 / 112 emergency hotline guidance',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sosRepositoryProvider.overrideWithValue(_FakeSosRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: ResidentHomeSosScreen(activeMembership: null),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Emergency110GuidanceCard), findsOneWidget);
      expect(find.text('110 · Kepolisian'), findsOneWidget);
      expect(find.text('112 · Darurat Nasional'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Officer sees ActiveSosBanner, broadcasts 200 m resident alert, and completes Menuju Lokasi -> Di Lokasi -> Selesai in Dark Mode',
    (tester) async {
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final sosRepo = _FakeSosRepository(initialEvents: [_activeSos()]);
      final router = GoRouter(
        initialLocation: AppRoutes.officerHome,
        routes: [
          GoRoute(
            path: AppRoutes.officerHome,
            builder: (_, _) => const RoleShell(role: SiteRole.officer),
          ),
          GoRoute(
            path: AppRoutes.sosDetailPattern,
            builder: (_, state) => SosDetailTrackerScreen(
              sosId: state.pathParameters['sosId']!,
              nowProvider: () => DateTime.utc(2026, 4, 21, 15, 1, 20),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'off-1', email: 'off@ronda.id'),
                [officerMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pinned ActiveSosBanner appears on Officer shell.
      expect(find.text('DARURAT SOS AKTIF: Kebakaran'), findsOneWidget);
      await tester.tap(find.text('Buka Pelacak'));
      await tester.pumpAndSettle();

      expect(find.text('Pelacak Darurat SOS'), findsOneWidget);
      expect(find.text('Menunggu Respons'), findsOneWidget);

      void clearTrackerSnacks() {
        ScaffoldMessenger.of(
          tester.element(find.byType(Scaffold).last),
        ).clearSnackBars();
      }

      final trackerScrollable = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;

      // Acknowledge -> Broadcast 200 m -> On Scene -> Resolve in top-to-bottom order.
      await tester.scrollUntilVisible(
        find.text('Tanggapi & Menuju Lokasi'),
        200,
        scrollable: trackerScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tanggapi & Menuju Lokasi'));
      await tester.pumpAndSettle();
      expect(sosRepo.ackCalls, 1);
      expect(find.text('Menuju Lokasi'), findsOneWidget);

      clearTrackerSnacks();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Siarkan ke Warga 200 m'),
        150,
        scrollable: trackerScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Siarkan ke Warga 200 m'));
      await tester.pumpAndSettle();
      expect(sosRepo.broadcastCalls, 1);
      expect(find.text('Siaran Warga 200 m Aktif'), findsOneWidget);

      clearTrackerSnacks();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tandai Saya Sudah di Lokasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tandai Saya Sudah di Lokasi'));
      await tester.pumpAndSettle();
      expect(sosRepo.onSceneCalls, 1);
      expect(find.text('Di Lokasi'), findsOneWidget);

      clearTrackerSnacks();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Selesaikan SOS'),
        150,
        scrollable: trackerScrollable,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Selesaikan SOS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesaikan SOS'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Api kecil di gardu dipadamkan dengan APAR',
      );
      await tester.tap(find.text('Tandai Selesai'));
      await tester.pumpAndSettle();

      expect(sosRepo.resolveCalls, 1);
      expect(find.text('Selesai'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Resident triggers Tier 2 3s SOS on 390x844 Light, cancels call, and PatrolMapCanvas renders active SOS marker',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final residentMembership = _membership(SiteRole.resident, 'res-1');
      final sosRepo = _FakeSosRepository();
      final checkpoint = Checkpoint(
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
      final router = GoRouter(
        initialLocation: AppRoutes.residentHome,
        routes: [
          GoRoute(
            path: AppRoutes.residentHome,
            builder: (_, _) => Scaffold(
              body: ResidentHomeSosScreen(
                activeMembership: residentMembership,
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
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'res-1', email: 'warga@ronda.id'),
                [residentMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(residentMembership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value([checkpoint])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => {
                'cp-1': CheckpointPatrolSummary(
                  checkpointId: 'cp-1',
                  verifiedCount: 2,
                  lastVerifiedAt: DateTime.utc(2026, 4, 21, 14),
                ),
              },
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

      expect(
        find.text('1 dari 1 pos patroli terverifikasi dalam 24 jam terakhir.'),
        findsOneWidget,
      );

      // Select Tier 2 Massal, then scroll the entire SOS button into view and hold 3 seconds.
      final homeScrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('2. Darurat Massal Radius 200 m'),
        200,
        scrollable: homeScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('2. Darurat Massal Radius 200 m'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(
          'Ketukan singkat tidak akan memicu alarm. Tahan 3 detik saat kondisi darurat.',
        ),
        200,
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

      expect(sosRepo.triggerCalls, 1);
      expect(sosRepo.lastTriggeredTier, SosTier.massal);
      expect(find.text('Pelacak Darurat SOS'), findsOneWidget);

      // Resident cancels call cleanly without jargon.
      final cancelScrollable = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Batalkan Panggilan Darurat'),
        200,
        scrollable: cancelScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batalkan Panggilan Darurat'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Tertekan tidak sengaja saat memeriksa aplikasi',
      );
      await tester.tap(find.text('Konfirmasi Batal'));
      await tester.pumpAndSettle();

      expect(sosRepo.cancelCalls, 1);
      expect(find.text('Dibatalkan Pelapor'), findsOneWidget);

      // PatrolMapCanvas renders active SOS marker and fires onTapSos.
      SosEvent? tappedSos;
      final controller = MapController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: PatrolMapCanvas(
              siteId: 'site-1',
              role: SiteRole.officer,
              mapController: controller,
              initialCenter: const LatLng(-6.2005, 106.8171),
              enableTiles: false,
              checkpoints: [checkpoint],
              summaryById: const {},
              isAdminPlacing: false,
              activeSosEvents: [_activeSos()],
              onTapSos: (sos) => tappedSos = sos,
              onTapMap: (_) {},
              onTapCheckpoint: (_) {},
              onRecenter: () {},
              onAdminAddAction: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.emergency_rounded));
      await tester.pumpAndSettle();
      expect(tappedSos?.id, 'sos-42');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Regression (Bug #3): ActiveSosBanner Buka Pelacak passes WCAG AA (>= 4.5:1) in Light and Dark at 360x800 with zero overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final mode in <(String, ThemeData)>[
        ('Light', AppTheme.light()),
        ('Dark', AppTheme.dark()),
      ]) {
        final sosRepo = _FakeSosRepository(initialEvents: [_activeSos()]);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [sosRepositoryProvider.overrideWithValue(sosRepo)],
            child: MaterialApp(
              theme: mode.$2,
              home: const Scaffold(
                body: ActiveSosBanner(siteId: 'site-1', role: SiteRole.officer),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: mode.$1);
        final btnFinder = find.widgetWithText(OutlinedButton, 'Buka Pelacak');
        expect(btnFinder, findsOneWidget, reason: mode.$1);
        expect(tester.getRect(btnFinder).right, lessThanOrEqualTo(360));

        final textFinder = find.text('Buka Pelacak');
        final textElement = tester.element(textFinder);
        final textWidget = tester.widget<Text>(textFinder);
        final resolvedFg =
            textWidget.style?.color ?? DefaultTextStyle.of(textElement).style.color!;
        final btnMaterial = tester.widget<Material>(
          find.descendant(of: btnFinder, matching: find.byType(Material)).first,
        );
        final resolvedBg = btnMaterial.color!;
        final ratio = _contrastRatio(resolvedFg, resolvedBg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${mode.$1} Buka Pelacak contrast ratio was $ratio',
        );
      }
    },
  );

  testWidgets(
    'Regression (Bug #4): Officer RoleShell opens OfficerSosProfileTab on Wilayah tab and Darurat SOS pill, and Crimson hero keeps checklist visible',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final checkpoint = Checkpoint(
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

      // 1. Without active SOS: Darurat SOS quick pill and Wilayah dock tab open OfficerSosProfileTab.
      final emptySosRepo = _FakeSosRepository();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'off-1', email: 'off@ronda.id'),
                [officerMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(emptySosRepo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value([checkpoint])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RoleShell(role: SiteRole.officer),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Darurat SOS'), findsOneWidget);
      await tester.tap(find.text('Darurat SOS'));
      await tester.pumpAndSettle();

      expect(find.byType(OfficerSosProfileTab), findsOneWidget);
      expect(find.text('Antrean Darurat Aktif (0)'), findsOneWidget);
      expect(find.byType(SosHoldButton), findsOneWidget);
      expect(find.text('Profil & Tema'), findsOneWidget);

      await tester.tap(find.text('Beranda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wilayah'));
      await tester.pumpAndSettle();
      expect(find.byType(OfficerSosProfileTab), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. With active SOS: Crimson hero shows SOS Aktif + Tanggapi Darurat SOS and keeps checklist visible.
      final activeSosRepo = _FakeSosRepository(initialEvents: [_activeSos()]);
      final router = GoRouter(
        initialLocation: AppRoutes.officerHome,
        routes: [
          GoRoute(
            path: AppRoutes.officerHome,
            builder: (_, _) => const RoleShell(role: SiteRole.officer),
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
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'off-1', email: 'off@ronda.id'),
                [officerMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(activeSosRepo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value([checkpoint])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            officerShiftGateProvider('site-1').overrideWithValue(
              OfficerShiftGateState(
                activeShift: PatrolSchedule(
                  id: 'sch-sos-active',
                  siteId: 'site-1',
                  officerId: 'off-1',
                  shiftName: 'Shift Malam',
                  shiftDate: DateTime.utc(2026, 4, 21),
                  startsAt: DateTime.utc(2026, 4, 21, 15, 0),
                  endsAt: DateTime.utc(2026, 4, 21, 23, 0),
                  status: ScheduleStatus.scheduled,
                  createdAt: DateTime.utc(2026, 4, 20),
                ),
              ),
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final hero = tester.widget<V3AmbientHeroCard>(
        find.byType(V3AmbientHeroCard),
      );
      expect(hero.mood, V3HeroMood.activeSosCrimson);
      expect(find.text('SOS Aktif: Kebakaran · Warga Blok C4'), findsOneWidget);
      expect(find.text('Tanggapi Darurat SOS'), findsOneWidget);
      expect(find.text('Gerbang Utama'), findsOneWidget);

      await tester.tap(find.text('Tanggapi Darurat SOS'));
      await tester.pumpAndSettle();
      expect(find.text('Pelacak Darurat SOS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Regression (Bug #4): SosDetailTrackerScreen renders single Selesaikan SOS FilledButton when onScene in Light and Dark',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final onSceneSos = SosEvent(
        id: 'sos-42',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: SosCategory.kebakaran,
        tier: SosTier.regu,
        broadcastRadiusMeters: 200,
        latitude: -6.2005,
        longitude: 106.8171,
        addressNote: 'Blok C4 No. 12',
        note: 'Asap tebal dari gardu samping rumah.',
        status: SosStatus.onScene,
        triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
        acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 1),
        onSceneAt: DateTime.utc(2026, 4, 21, 15, 3),
        responderId: 'off-1',
        responderName: 'Petugas Jaga A',
        reporterName: 'Warga Blok C4',
      );

      for (final mode in <(String, ThemeData)>[
        ('Light', AppTheme.light()),
        ('Dark', AppTheme.dark()),
      ]) {
        final sosRepo = _FakeSosRepository(initialEvents: [onSceneSos]);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              activeMembershipProvider.overrideWithValue(officerMembership),
              sosRepositoryProvider.overrideWithValue(sosRepo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              theme: mode.$2,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 800),
                  padding: EdgeInsets.only(bottom: 24),
                  viewPadding: EdgeInsets.only(bottom: 24),
                ),
                child: SosDetailTrackerScreen(sosId: 'sos-42'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final trackerScrollable = find
            .descendant(
              of: find.byType(SosDetailTrackerScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Selesaikan SOS'),
          150,
          scrollable: trackerScrollable,
        );
        await tester.pumpAndSettle();

        expect(find.text('Selesaikan SOS'), findsOneWidget, reason: mode.$1);
        expect(
          find.ancestor(
            of: find.text('Selesaikan SOS'),
            matching: find.byWidgetPredicate((w) => w is FilledButton),
          ),
          findsOneWidget,
          reason: mode.$1,
        );
        expect(
          find.ancestor(
            of: find.text('Selesaikan SOS'),
            matching: find.byWidgetPredicate((w) => w is OutlinedButton),
          ),
          findsNothing,
          reason: mode.$1,
        );
        expect(tester.takeException(), isNull, reason: mode.$1);
      }
    },
  );

  testWidgets(
    'ReportsHubScreen 3-tab switch fits 360 dp, filters SosHistoryListView, and opens tracker with pop back',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final adminMembership = _membership(SiteRole.admin, 'admin-1');
      final activeSos = SosEvent(
        id: 'sos-active-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: SosCategory.pencurian,
        tier: SosTier.regu,
        broadcastRadiusMeters: 200,
        latitude: -6.2001,
        longitude: 106.8169,
        addressNote: 'Blok A2 No. 5',
        note: 'Gerbang dibuka paksa.',
        status: SosStatus.open,
        triggeredAt: DateTime.utc(2026, 4, 21, 14, 0),
        reporterName: 'Warga Blok A2',
      );
      final resolvedSos = SosEvent(
        id: 'sos-resolved-1',
        siteId: 'site-1',
        reporterId: 'res-2',
        category: SosCategory.kebakaran,
        tier: SosTier.massal,
        broadcastRadiusMeters: 200,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 0),
        latitude: -6.2005,
        longitude: 106.8171,
        addressNote: 'Blok C4 No. 12',
        note: 'Api di gardu listrik.',
        status: SosStatus.resolved,
        triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
        acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 1),
        onSceneAt: DateTime.utc(2026, 4, 21, 15, 3),
        resolvedAt: DateTime.utc(2026, 4, 21, 15, 10),
        resolutionNote: 'Api dipadamkan dengan APAR.',
        resolutionPhotoPath: 'site-1/sos/off-1/resolved_sos-resolved-1.jpg',
        responderId: 'off-1',
        responderName: 'Petugas Jaga A',
        reporterName: 'Warga Blok C4',
      );
      final falseAlarmSos = SosEvent(
        id: 'sos-cancel-1',
        siteId: 'site-1',
        reporterId: 'res-3',
        category: SosCategory.medis,
        tier: SosTier.regu,
        broadcastRadiusMeters: 200,
        latitude: -6.2009,
        longitude: 106.8174,
        addressNote: 'Blok D1',
        note: '',
        status: SosStatus.cancelledFalseAlarm,
        triggeredAt: DateTime.utc(2026, 4, 21, 13, 0),
        cancelReason: 'Tombol tidak sengaja tertekan anak.',
        reporterName: 'Warga Blok D1',
      );
      final sosRepo = _FakeSosRepository(
        initialEvents: [activeSos, resolvedSos, falseAlarmSos],
      );
      final watch = EmptyHouseWatch(
        id: 'w-1',
        siteId: 'site-1',
        residentId: 'res-1',
        houseLabel: 'Blok C4 No. 12',
        latitude: -6.2005,
        longitude: 106.8171,
        startDate: DateTime.utc(2026, 4, 20),
        endDate: DateTime.utc(2026, 4, 28),
        emergencyContact: '08123456789',
        notes: 'Lampu teras nyala otomatis.',
        status: EmptyHouseStatus.active,
        createdAt: DateTime.utc(2026, 4, 19),
        residentName: 'Warga Blok C4',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(adminMembership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            incidentReportsProvider(
              const ReportQueryKey(siteId: 'site-1'),
            ).overrideWith(
              (_) => Stream.value(const <IncidentReport>[]),
            ),
            emptyHouseWatchesProvider('site-1').overrideWith(
              (_) => Stream.value(<EmptyHouseWatch>[watch]),
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            evidenceImageProviderOverride.overrideWithValue(
              (_) => MemoryImage(_kTestPng),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ReportsHubScreen(activeMembership: adminMembership),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify all 3 compact segments fit 360 dp without overflow.
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.text('Riwayat SOS'), findsOneWidget);
      expect(find.text('Titip Rumah (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Riwayat SOS tab.
      await tester.tap(find.text('Riwayat SOS'));
      await tester.pumpAndSettle();
      expect(find.byType(SosHistoryListView), findsOneWidget);
      expect(find.text('Pencurian'), findsOneWidget);

      // Filter by Selesai and verify resolved chronology + evidence photo.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Kebakaran'), findsOneWidget);
      expect(find.text('Pencurian'), findsNothing);
      expect(find.text('Darurat Massal'), findsOneWidget);
      expect(find.text('Api dipadamkan dengan APAR.'), findsOneWidget);
      expect(find.text('1 mnt 0 dtk'), findsOneWidget);
      expect(find.byType(EvidencePhotoPreview), findsOneWidget);

      // Filter by Alarm Palsu (scroll horizontal chip strip into view on 360 dp).
      final alarmPalsuChip = find.widgetWithText(ChoiceChip, 'Alarm Palsu');
      await tester.ensureVisible(alarmPalsuChip);
      await tester.pumpAndSettle();
      await tester.tap(alarmPalsuChip);
      await tester.pumpAndSettle();
      expect(find.text('Darurat Medis'), findsOneWidget);
      expect(
        find.text('Tombol tidak sengaja tertekan anak.'),
        findsOneWidget,
      );

      // Filter by Aktif and tap card header to open SosDetailTrackerScreen.
      final aktifChip = find.widgetWithText(ChoiceChip, 'Aktif');
      await tester.ensureVisible(aktifChip);
      await tester.pumpAndSettle();
      await tester.tap(aktifChip);
      await tester.pumpAndSettle();
      expect(find.text('Pencurian'), findsOneWidget);
      await tester.tap(find.text('Pencurian'));
      await tester.pumpAndSettle();

      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);
      expect(find.text('Pelacak Darurat SOS'), findsOneWidget);

      // Pop back cleanly to Riwayat SOS.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(SosHistoryListView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Officer resolves SOS with photo in SosResolveDialog and zooms resolved evidence photo',
    (tester) async {
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final onSceneSos = SosEvent(
        id: 'sos-photo-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: SosCategory.kebakaran,
        tier: SosTier.regu,
        broadcastRadiusMeters: 200,
        latitude: -6.2005,
        longitude: 106.8171,
        addressNote: 'Blok C4 No. 12',
        note: 'Api di gardu listrik.',
        status: SosStatus.onScene,
        triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
        acknowledgedAt: DateTime.utc(2026, 4, 21, 15, 1),
        onSceneAt: DateTime.utc(2026, 4, 21, 15, 3),
        responderId: 'off-1',
        responderName: 'Petugas Jaga A',
        reporterName: 'Warga Blok C4',
      );
      final sosRepo = _FakeSosRepository(initialEvents: [onSceneSos]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
            evidenceImageProviderOverride.overrideWithValue(
              (_) => MemoryImage(_kTestPng),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: SosDetailTrackerScreen(
              sosId: 'sos-photo-1',
              photoPicker: (_) async => (
                path: '/tmp/sos_bukti.jpg',
                bytes: _kTestPng,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trackerScrollable = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Selesaikan SOS'),
        150,
        scrollable: trackerScrollable,
      );
      await tester.tap(find.text('Selesaikan SOS'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        'Api kecil padam dan gardu diamankan.',
      );
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      expect(find.text('Ganti Foto'), findsOneWidget);
      expect(find.text('Hapus Foto'), findsOneWidget);

      // Remove and re-attach to verify photo controls.
      await tester.tap(find.text('Hapus Foto'));
      await tester.pumpAndSettle();
      expect(find.text('Ambil Foto'), findsOneWidget);

      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tandai Selesai'));
      await tester.pumpAndSettle();

      expect(sosRepo.resolveCalls, 1);
      expect(sosRepo.lastResolvedPhotoPath, '/tmp/sos_bukti.jpg');
      expect(sosRepo.lastResolvedPhotoBytes, isNotNull);

      await tester.scrollUntilVisible(
        find.text('Foto Bukti Penyelesaian SOS'),
        150,
        scrollable: trackerScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Foto Bukti Penyelesaian SOS'), findsOneWidget);
      expect(find.byType(EvidencePhotoPreview), findsOneWidget);
      expect(sosRepo.signedUrlCalls, greaterThanOrEqualTo(1));

      // Tap preview thumbnail to open full-screen zoomable viewer.
      await tester.tap(find.byType(EvidencePhotoPreview));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup Pratinjau'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'PushNotificationService initializes local channel, Android 13 permission, cold-start tap, and shared dedupe without Firebase',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final details = PushNotificationService.buildSosAndroidNotificationDetails();
      expect(details.channelId, Env.sosNotificationChannelId);
      expect(details.importance, Importance.max);
      expect(details.priority, Priority.max);
      expect(details.visibility, NotificationVisibility.public);
      expect(details.category, AndroidNotificationCategory.alarm);
      expect(details.fullScreenIntent, isFalse);
      expect(details.playSound, isTrue);
      expect(details.audioAttributesUsage, AudioAttributesUsage.alarm);
      expect(details.enableVibration, isTrue);

      const channel = MethodChannel('dexterous.com/flutter/local_notifications');
      final methodCalls = <String>[];
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (call) async {
          methodCalls.add(call.method);
          switch (call.method) {
            case 'initialize':
              return true;
            case 'requestNotificationsPermission':
              return true;
            case 'getNotificationAppLaunchDetails':
              return <String, dynamic>{
                'notificationLaunchedApp': true,
                'notificationResponse': <String, dynamic>{
                  'notificationId': 7,
                  'actionId': null,
                  'input': null,
                  'notificationResponseType': 0,
                  'payload': 'sos-cold-1',
                  'data': <String, dynamic>{},
                },
              };
            default:
              return null;
          }
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final openedRoutes = <String>[];
      final spied = <LocalSosNotificationRecord>[];
      final service = PushNotificationService(
        onShowLocalNotification: spied.add,
      );
      addTearDown(service.dispose);

      final ready = await service.initialize(
        sosRepository: const UnconfiguredSosRepository(),
        onOpenSosRoute: openedRoutes.add,
      );

      expect(ready, isTrue);
      expect(service.isInitialized, isTrue);
      expect(methodCalls, contains('initialize'));
      if (Env.sosNotificationChannelId != 'rondadigital_sos_alarm') {
        expect(methodCalls, contains('deleteNotificationChannel'));
      }
      expect(methodCalls, contains('createNotificationChannel'));
      expect(methodCalls, contains('requestNotificationsPermission'));
      expect(methodCalls, contains('getNotificationAppLaunchDetails'));
      expect(openedRoutes, ['/sos/sos-cold-1']);

      // Subsequent initialize updates navigation callback on remount.
      final updatedRoutes = <String>[];
      await service.initialize(
        sosRepository: const UnconfiguredSosRepository(),
        onOpenSosRoute: updatedRoutes.add,
      );
      service.handleNotificationTapPayload('sos-tap-9');
      expect(updatedRoutes, ['/sos/sos-tap-9']);

      // Shared deduplication between showLocalSosNotification and showForegroundSosAlert.
      final dedupeKey = PushNotificationService.buildSosDedupeKey(
        sosId: 'sos-77',
        statusValue: 'open',
        isEscalated: false,
      );
      final firstShown = await service.showLocalSosNotification(
        sosId: 'sos-77',
        dedupeKey: dedupeKey,
        title: 'DARURAT SOS BARU: Kebakaran',
        body: 'Warga Blok C4 memicu panggilan darurat petugas jaga.',
      );
      final duplicateShown = await service.showLocalSosNotification(
        sosId: 'sos-77',
        dedupeKey: dedupeKey,
        title: 'DARURAT SOS BARU: Kebakaran',
        body: 'Duplikat',
      );
      await service.showForegroundSosAlert(
        const RemoteMessage(
          data: <String, dynamic>{
            'sos_id': 'sos-77',
            'status': 'open',
            'is_escalation': 'false',
          },
          notification: RemoteNotification(
            title: 'DARURAT SOS: Kebakaran',
            body: 'FCM duplikat',
          ),
        ),
      );
      expect(firstShown, isTrue);
      expect(duplicateShown, isFalse);
      expect(spied.length, 1);
      expect(spied.single.payload, 'sos-77');
      expect(spied.single.androidDetails.fullScreenIntent, isFalse);
    },
  );

  testWidgets(
    'SosRealtimeNotificationWatcher prevents startup spam, fires all 4 transitions with dedupe, and routes tap to /sos/<sosId>',
    (tester) async {
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final existingOpen = _makeSos(
        id: 'sos-existing',
        reporterId: 'res-9',
        status: SosStatus.open,
      );
      final existingResolved = _makeSos(
        id: 'sos-old',
        reporterId: 'res-8',
        status: SosStatus.resolved,
        resolutionNote: 'Sudah aman.',
      );
      final liveRepo = _LiveSosRepository(
        initialEvents: [existingOpen, existingResolved],
      );
      addTearDown(liveRepo.close);

      final recorded = <LocalSosNotificationRecord>[];
      final pushService = PushNotificationService(
        onShowLocalNotification: recorded.add,
      );
      addTearDown(pushService.dispose);

      final router = GoRouter(
        initialLocation: AppRoutes.officerHome,
        routes: [
          GoRoute(
            path: AppRoutes.officerHome,
            builder: (_, _) => const RoleShell(role: SiteRole.officer),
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
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'off-1', email: 'off@ronda.id'),
                [officerMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(liveRepo),
            pushNotificationServiceProvider.overrideWithValue(pushService),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Anti-spam initial snapshot: zero notifications on initial load.
      expect(recorded, isEmpty);

      // Previously unseen terminal row from history must be ignored silently.
      liveRepo.emitAll([
        existingOpen,
        existingResolved,
        _makeSos(
          id: 'sos-ancient-resolved',
          reporterId: 'res-7',
          status: SosStatus.resolved,
        ),
      ]);
      await tester.pumpAndSettle();
      expect(recorded, isEmpty);

      // (a) Self-reported open SOS must NEVER ring "SOS Baru" on reporter's own device.
      final selfSos = _makeSos(
        id: 'sos-self',
        reporterId: 'off-1',
        status: SosStatus.open,
      );
      liveRepo.emitAll([selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded, isEmpty);

      // (a) New open SOS from resident triggers high-priority alarm for Officer.
      final liveSos = _makeSos(
        id: 'sos-live-1',
        reporterId: 'res-1',
        status: SosStatus.open,
        category: SosCategory.kebakaran,
      );
      liveRepo.emitAll([liveSos, selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded.length, 1);
      expect(recorded.last.sosId, 'sos-live-1');
      expect(recorded.last.title, contains('DARURAT SOS BARU'));
      expect(recorded.last.title, isNot(contains('\u2014')));

      // Re-emitting identical snapshot is deduplicated.
      liveRepo.emitAll([liveSos, selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded.length, 1);

      // (b) Escalation when isEscalated turns true.
      final escalatedSos = _makeSos(
        id: 'sos-live-1',
        reporterId: 'res-1',
        status: SosStatus.open,
        category: SosCategory.kebakaran,
        escalatedAt: DateTime.utc(2026, 4, 21, 15, 3),
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 3),
      );
      liveRepo.emitAll([escalatedSos, selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded.length, 2);
      expect(recorded.last.title, contains('ESKALASI DARURAT SOS'));

      // (c) Handling update: acknowledged (Menuju Lokasi) with explicit responder name.
      final ackSos = _makeSos(
        id: 'sos-live-1',
        reporterId: 'res-1',
        status: SosStatus.acknowledged,
        category: SosCategory.kebakaran,
        escalatedAt: DateTime.utc(2026, 4, 21, 15, 3),
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 3),
        responderName: 'Budi Santoso',
      );
      liveRepo.emitAll([ackSos, selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded.length, 3);
      expect(recorded.last.title, contains('Menuju Lokasi'));
      expect(recorded.last.body, contains('Budi Santoso'));

      // (c) Handling update: onScene (Di Lokasi) with fallback 'Petugas Jaga'.
      final onSceneSos = _makeSos(
        id: 'sos-live-1',
        reporterId: 'res-1',
        status: SosStatus.onScene,
        category: SosCategory.kebakaran,
        escalatedAt: DateTime.utc(2026, 4, 21, 15, 3),
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 3),
        responderName: null,
      );
      liveRepo.emitAll([onSceneSos, selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded.length, 4);
      expect(recorded.last.title, contains('Di Lokasi'));
      expect(recorded.last.body, contains('Petugas Jaga'));

      // (d) Closure: resolved -> Selesai.
      final resolvedSos = _makeSos(
        id: 'sos-live-1',
        reporterId: 'res-1',
        status: SosStatus.resolved,
        category: SosCategory.kebakaran,
        escalatedAt: DateTime.utc(2026, 4, 21, 15, 3),
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 3),
        resolutionNote: 'Api berhasil dipadamkan.',
      );
      liveRepo.emitAll([resolvedSos, selfSos, existingOpen, existingResolved]);
      await tester.pumpAndSettle();
      expect(recorded.length, 5);
      expect(recorded.last.title, contains('SELESAI'));
      expect(recorded.last.body, contains('Selesai'));

      // (b) Manual 200m broadcast transition + (d) cancelledFalseAlarm closure -> Dibatalkan.
      final sos2Open = _makeSos(
        id: 'sos-live-2',
        reporterId: 'res-2',
        status: SosStatus.open,
        category: SosCategory.pencurian,
      );
      liveRepo.emitAll([sos2Open, resolvedSos, existingOpen]);
      await tester.pumpAndSettle();
      expect(recorded.length, 6);

      final sos2Broadcast = _makeSos(
        id: 'sos-live-2',
        reporterId: 'res-2',
        status: SosStatus.open,
        category: SosCategory.pencurian,
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 5),
      );
      liveRepo.emitAll([sos2Broadcast, resolvedSos, existingOpen]);
      await tester.pumpAndSettle();
      expect(recorded.length, 7);
      expect(recorded.last.title, contains('SIARAN DARURAT WARGA 200 M'));

      final sos2Cancelled = _makeSos(
        id: 'sos-live-2',
        reporterId: 'res-2',
        status: SosStatus.cancelledFalseAlarm,
        category: SosCategory.pencurian,
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 5),
        cancelReason: 'Alarm tertekan tidak sengaja.',
      );
      liveRepo.emitAll([sos2Cancelled, resolvedSos, existingOpen]);
      await tester.pumpAndSettle();
      expect(recorded.length, 8);
      expect(recorded.last.title, contains('DIBATALKAN'));
      expect(recorded.last.body, contains('Dibatalkan'));

      // Tapping notification payload routes directly to /sos/<sosId>.
      pushService.handleNotificationTapPayload(recorded.last.payload);
      await tester.pumpAndSettle();
      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);
      expect(find.text('Pelacak Darurat SOS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SosRealtimeNotificationWatcher enforces Resident massal-only open alert, self-reporter suppression, and Admin open alert',
    (tester) async {
      // 1. Resident receives Tier 2 massal open SOS from neighbor, ignores Tier 1 regu, and ignores own massal open SOS.
      final residentMembership = _membership(SiteRole.resident, 'res-2');
      final residentRepo = _LiveSosRepository();
      addTearDown(residentRepo.close);
      final residentAlerts = <LocalSosNotificationRecord>[];
      final residentPush = PushNotificationService(
        onShowLocalNotification: residentAlerts.add,
      );
      addTearDown(residentPush.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'res-2', email: 'warga2@ronda.id'),
                [residentMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(residentMembership),
            sosRepositoryProvider.overrideWithValue(residentRepo),
            pushNotificationServiceProvider.overrideWithValue(residentPush),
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

      // Neighbor Tier 1 regu SOS -> silent for non-reporter resident.
      final neighborRegu = _makeSos(
        id: 'sos-regu-1',
        reporterId: 'res-1',
        tier: SosTier.regu,
        status: SosStatus.open,
      );
      residentRepo.emitAll([neighborRegu]);
      await tester.pumpAndSettle();
      expect(residentAlerts, isEmpty);

      // Own Tier 2 massal SOS -> silent on reporter's own device.
      final ownMassal = _makeSos(
        id: 'sos-own-massal',
        reporterId: 'res-2',
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 0),
        status: SosStatus.open,
      );
      residentRepo.emitAll([ownMassal, neighborRegu]);
      await tester.pumpAndSettle();
      expect(residentAlerts, isEmpty);

      // Neighbor Tier 2 massal SOS -> triggers DARURAT MASSAL alarm for resident.
      final neighborMassal = _makeSos(
        id: 'sos-massal-1',
        reporterId: 'res-1',
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 1),
        status: SosStatus.open,
      );
      residentRepo.emitAll([neighborMassal, ownMassal, neighborRegu]);
      await tester.pumpAndSettle();
      expect(residentAlerts.length, 1);
      expect(residentAlerts.single.title, contains('DARURAT MASSAL'));

      // Reporter still receives handling update when Officer responds to own SOS.
      final ownAck = _makeSos(
        id: 'sos-own-massal',
        reporterId: 'res-2',
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 0),
        status: SosStatus.acknowledged,
        responderName: 'Petugas Jaga A',
      );
      residentRepo.emitAll([neighborMassal, ownAck, neighborRegu]);
      await tester.pumpAndSettle();
      expect(residentAlerts.length, 2);
      expect(residentAlerts.last.body, contains('Petugas Jaga A'));

      // 2. Admin receives Tier 1 regu open SOS from resident.
      final adminMembership = _membership(SiteRole.admin, 'admin-1');
      final adminRepo = _LiveSosRepository();
      addTearDown(adminRepo.close);
      final adminAlerts = <LocalSosNotificationRecord>[];
      final adminPush = PushNotificationService(
        onShowLocalNotification: adminAlerts.add,
      );
      addTearDown(adminPush.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'admin-1', email: 'admin@ronda.id'),
                [adminMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(adminMembership),
            sosRepositoryProvider.overrideWithValue(adminRepo),
            pushNotificationServiceProvider.overrideWithValue(adminPush),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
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

      adminRepo.emitAll([neighborRegu]);
      await tester.pumpAndSettle();
      expect(adminAlerts.length, 1);
      expect(adminAlerts.single.title, contains('DARURAT SOS BARU'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RoleShell onResume refreshes SOS and schedules, and SosDetailTrackerScreen refreshes on resume and 5s timer until closed',
    (tester) async {
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final sosRepo = _FakeSosRepository(initialEvents: [_activeSos()]);
      final scheduleRepo = _CountingScheduleRepository();

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'off-1', email: 'off@ronda.id'),
                [officerMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            scheduleRepositoryProvider.overrideWithValue(scheduleRepo),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RoleShell(role: SiteRole.officer),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Jadwal tab so siteMonthSchedulesProvider has an active listener.
      await tester.tap(find.text('Jadwal'));
      await tester.pumpAndSettle();

      final activeBeforeResume = sosRepo.watchActiveCalls;
      final historyBeforeResume = sosRepo.watchHistoryCalls;
      final schedulesBeforeResume = scheduleRepo.watchSchedulesCalls;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(sosRepo.watchActiveCalls, greaterThan(activeBeforeResume));
      expect(sosRepo.watchHistoryCalls, greaterThan(historyBeforeResume));
      expect(
        scheduleRepo.watchSchedulesCalls,
        greaterThan(schedulesBeforeResume),
      );

      // Now verify SosDetailTrackerScreen resume refresh + 5-second active fallback polling.
      final trackerRepo = _FakeSosRepository(initialEvents: [_activeSos()]);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(trackerRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SosDetailTrackerScreen(sosId: 'sos-42'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Menunggu Respons'), findsOneWidget);

      final trackerActiveBeforeResume = trackerRepo.watchActiveCalls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        trackerRepo.watchActiveCalls,
        greaterThan(trackerActiveBeforeResume),
      );

      // Remote officer acknowledges SOS; 5-second periodic fallback refreshes UI automatically.
      trackerRepo.setEvents([
        _makeSos(
          id: 'sos-42',
          reporterId: 'res-1',
          category: SosCategory.kebakaran,
          status: SosStatus.acknowledged,
          responderName: 'Petugas Jaga A',
        ),
      ]);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Menuju Lokasi'), findsOneWidget);

      // Remote officer resolves SOS; 5-second tick picks up closure and cancels timer immediately.
      trackerRepo.setEvents([
        _makeSos(
          id: 'sos-42',
          reporterId: 'res-1',
          category: SosCategory.kebakaran,
          status: SosStatus.resolved,
          responderName: 'Petugas Jaga A',
          resolutionNote: 'Selesai ditangani.',
        ),
      ]);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Selesai'), findsOneWidget);

      final activeAfterClosure = trackerRepo.watchActiveCalls;
      final historyAfterClosure = trackerRepo.watchHistoryCalls;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(trackerRepo.watchActiveCalls, activeAfterClosure);
      expect(trackerRepo.watchHistoryCalls, historyAfterClosure);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'PushNotificationService fetches real FCM token, handles onTokenRefresh, preserves cache across unregister, and background handler no-ops in test',
    () async {
      await firebaseMessagingBackgroundHandler(const RemoteMessage());

      final refreshController = StreamController<String>.broadcast();
      addTearDown(refreshController.close);

      const initialToken = 'fcm_reg_token_real_alpha_0123456789abcdef';
      const refreshedToken = 'fcm_reg_token_real_beta_fedcba9876543210';
      final sosRepo = _FakeSosRepository();
      final service = PushNotificationService(
        fcmTokenFetcher: () async => initialToken,
        fcmTokenRefreshStream: refreshController.stream,
      );
      addTearDown(service.dispose);

      final ok = await service.initialize(
        sosRepository: sosRepo,
        onOpenSosRoute: (_) {},
      );
      expect(ok, isTrue);
      expect(service.isFcmInitialized, isTrue);
      expect(service.cachedDeviceFcmToken, initialToken);
      expect(sosRepo.registeredTokens.length, 1);
      expect(sosRepo.registeredTokens.single.token, initialToken);

      // Token refresh updates cached token and registers the new token.
      refreshController.add(refreshedToken);
      await Future<void>.delayed(Duration.zero);
      expect(service.cachedDeviceFcmToken, refreshedToken);
      expect(sosRepo.registeredTokens.length, 2);
      expect(sosRepo.registeredTokens.last.token, refreshedToken);

      // Unregister removes token server-side while preserving cached token for next account.
      await service.unregisterCurrentToken(sosRepo);
      expect(sosRepo.removedTokens.length, 1);
      expect(sosRepo.removedTokens.single.token, refreshedToken);
      expect(service.cachedDeviceFcmToken, refreshedToken);

      // Next account login sync immediately re-registers the cached token.
      await service.syncTokenForCurrentUser(sosRepo);
      expect(sosRepo.registeredTokens.length, 3);
      expect(sosRepo.registeredTokens.last.token, refreshedToken);
    },
  );

  testWidgets(
    'RoleShell syncs cached FCM token automatically on Guest -> Login transition, onTokenRefresh, and app resume',
    (tester) async {
      const channel = MethodChannel('dexterous.com/flutter/local_notifications');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'initialize':
              case 'requestNotificationsPermission':
                return true;
              default:
                return null;
            }
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final authRepo = _MutableAuthSiteRepo();
      addTearDown(authRepo.dispose);

      final refreshController = StreamController<String>.broadcast();
      addTearDown(refreshController.close);

      const deviceToken = 'fcm_reg_token_guest_to_login_v1';
      const refreshedToken = 'fcm_reg_token_guest_to_login_v2';
      final sosRepo = _FakeSosRepository(
        currentUserReader: () => authRepo.currentUser,
      );
      final pushService = PushNotificationService(
        fcmTokenFetcher: () async => deviceToken,
        fcmTokenRefreshStream: refreshController.stream,
      );
      addTearDown(pushService.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(authRepo),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            pushNotificationServiceProvider.overrideWithValue(pushService),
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
      await tester.pump();

      // In Guest mode (currentUser == null), token is cached locally without persisting for null user.
      expect(pushService.isFcmInitialized, isTrue);
      expect(pushService.cachedDeviceFcmToken, deviceToken);
      expect(sosRepo.registeredTokens, isEmpty);

      // User logs in -> RoleShell authSessionProvider listener triggers syncTokenForCurrentUser.
      authRepo.emitUser(
        const AuthSessionUser(id: 'user-guest-1', email: 'warga@ronda.id'),
      );
      await tester.pumpAndSettle();
      await tester.pump();
      expect(sosRepo.registeredTokens.length, 1);
      expect(sosRepo.registeredTokens.single.userId, 'user-guest-1');
      expect(sosRepo.registeredTokens.single.token, deviceToken);

      // Token refresh updates registration for the active user.
      refreshController.add(refreshedToken);
      await tester.pumpAndSettle();
      await tester.pump();
      expect(sosRepo.registeredTokens.length, 2);
      expect(sosRepo.registeredTokens.last.userId, 'user-guest-1');
      expect(sosRepo.registeredTokens.last.token, refreshedToken);

      // App resume re-syncs latest token for the signed-in user.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.pump();
      expect(sosRepo.registeredTokens.length, 3);
      expect(sosRepo.registeredTokens.last.userId, 'user-guest-1');
      expect(sosRepo.registeredTokens.last.token, refreshedToken);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'PushNotificationService invokes native SOS siren via alarmChannelInvoker for critical alerts and stops on closure or tap',
    () async {
      final sirenCalls = <String>[];
      final spied = <LocalSosNotificationRecord>[];
      final service = PushNotificationService(
        onShowLocalNotification: spied.add,
        alarmChannelInvoker: (method) async {
          sirenCalls.add(method);
        },
      );
      addTearDown(service.dispose);

      // Local critical alert with playSiren: true invokes playSosAlarm once; duplicate is suppressed.
      final openKey = PushNotificationService.buildSosDedupeKey(
        sosId: 'sos-siren-1',
        statusValue: 'open',
        isEscalated: false,
      );
      expect(
        await service.showLocalSosNotification(
          sosId: 'sos-siren-1',
          dedupeKey: openKey,
          title: 'DARURAT SOS BARU: Kebakaran',
          body: 'Warga memicu alarm darurat.',
          playSiren: true,
        ),
        isTrue,
      );
      expect(
        await service.showLocalSosNotification(
          sosId: 'sos-siren-1',
          dedupeKey: openKey,
          title: 'DARURAT SOS BARU: Kebakaran',
          body: 'Duplikat',
          playSiren: true,
        ),
        isFalse,
      );
      await Future<void>.delayed(Duration.zero);
      expect(sirenCalls, ['playSosAlarm']);

      // Non-critical alert with playSiren: false does not invoke siren.
      expect(
        await service.showLocalSosNotification(
          sosId: 'sos-siren-1',
          dedupeKey: PushNotificationService.buildSosDedupeKey(
            sosId: 'sos-siren-1',
            statusValue: 'on_scene',
            isEscalated: false,
          ),
          title: 'STATUS SOS: Di Lokasi',
          body: 'Petugas tiba di lokasi.',
        ),
        isTrue,
      );
      await Future<void>.delayed(Duration.zero);
      expect(sirenCalls, ['playSosAlarm']);

      // Foreground FCM open & escalation play siren; resolved & cancelled stop siren.
      await service.showForegroundSosAlert(
        const RemoteMessage(
          data: <String, dynamic>{
            'sos_id': 'sos-siren-2',
            'status': 'open',
            'is_escalation': 'false',
          },
          notification: RemoteNotification(title: 'DARURAT', body: 'Open'),
        ),
      );
      await service.showForegroundSosAlert(
        const RemoteMessage(
          data: <String, dynamic>{
            'sos_id': 'sos-siren-2',
            'status': 'acknowledged',
            'is_escalation': 'true',
          },
          notification: RemoteNotification(title: 'ESKALASI', body: 'Escalated'),
        ),
      );
      await service.showForegroundSosAlert(
        const RemoteMessage(
          data: <String, dynamic>{
            'sos_id': 'sos-siren-2',
            'status': 'resolved',
            'is_escalation': 'false',
          },
          notification: RemoteNotification(title: 'SELESAI', body: 'Resolved'),
        ),
      );
      await service.showForegroundSosAlert(
        const RemoteMessage(
          data: <String, dynamic>{
            'sos_id': 'sos-siren-3',
            'status': 'cancelled_false_alarm',
            'is_escalation': 'false',
          },
          notification: RemoteNotification(title: 'BATAL', body: 'Cancelled'),
        ),
      );
      service.handleNotificationTapPayload('sos-siren-2');
      await Future<void>.delayed(Duration.zero);

      expect(sirenCalls, [
        'playSosAlarm',
        'playSosAlarm',
        'playSosAlarm',
        'stopSosAlarm',
        'stopSosAlarm',
        'stopSosAlarm',
      ]);
    },
  );

  testWidgets(
    'SosRealtimeNotificationWatcher, ActiveSosBanner, and SosDetailTrackerScreen drive native siren lifecycle cleanly',
    (tester) async {
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final liveRepo = _LiveSosRepository();
      addTearDown(liveRepo.close);

      final sirenCalls = <String>[];
      final pushService = PushNotificationService(
        alarmChannelInvoker: (method) async {
          sirenCalls.add(method);
        },
      );
      addTearDown(pushService.dispose);

      final router = GoRouter(
        initialLocation: AppRoutes.officerHome,
        routes: [
          GoRoute(
            path: AppRoutes.officerHome,
            builder: (_, _) => const RoleShell(role: SiteRole.officer),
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
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'off-1', email: 'off@ronda.id'),
                [officerMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(officerMembership),
            sosRepositoryProvider.overrideWithValue(liveRepo),
            pushNotificationServiceProvider.overrideWithValue(pushService),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(sirenCalls, isEmpty);

      // Self-reported open SOS must NEVER trigger siren.
      final selfSos = _makeSos(
        id: 'sos-self-siren',
        reporterId: 'off-1',
        status: SosStatus.open,
      );
      liveRepo.emitAll([selfSos]);
      await tester.pumpAndSettle();
      expect(sirenCalls, isEmpty);

      // Resident open SOS triggers playSosAlarm.
      final residentOpen = _makeSos(
        id: 'sos-siren-live',
        reporterId: 'res-1',
        status: SosStatus.open,
      );
      liveRepo.emitAll([residentOpen]);
      await tester.pumpAndSettle();
      expect(sirenCalls, ['playSosAlarm']);

      // Broadcast transition triggers playSosAlarm.
      final residentBroadcast = _makeSos(
        id: 'sos-siren-live',
        reporterId: 'res-1',
        status: SosStatus.open,
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 2),
      );
      liveRepo.emitAll([residentBroadcast]);
      await tester.pumpAndSettle();
      expect(sirenCalls, ['playSosAlarm', 'playSosAlarm']);

      // Escalation transition triggers playSosAlarm.
      final residentEscalated = _makeSos(
        id: 'sos-siren-live',
        reporterId: 'res-1',
        status: SosStatus.open,
        tier: SosTier.massal,
        broadcastToResidentsAt: DateTime.utc(2026, 4, 21, 15, 2),
        escalatedAt: DateTime.utc(2026, 4, 21, 15, 4),
      );
      liveRepo.emitAll([residentEscalated]);
      await tester.pumpAndSettle();
      expect(sirenCalls, ['playSosAlarm', 'playSosAlarm', 'playSosAlarm']);

      // Tapping Buka Pelacak on ActiveSosBanner and opening SosDetailTrackerScreen stops siren.
      sirenCalls.clear();
      await tester.tap(find.text('Buka Pelacak'));
      await tester.pumpAndSettle();
      expect(find.byType(SosDetailTrackerScreen), findsOneWidget);
      expect(sirenCalls, contains('stopSosAlarm'));
      expect(sirenCalls, isNot(contains('playSosAlarm')));

      // Officer tapping Tanggapi & Menuju Lokasi stops siren and transitions to acknowledged.
      sirenCalls.clear();
      final trackerScrollable = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Tanggapi & Menuju Lokasi'),
        200,
        scrollable: trackerScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tanggapi & Menuju Lokasi'));
      await tester.pumpAndSettle();
      expect(sirenCalls, contains('stopSosAlarm'));
      expect(sirenCalls, isNot(contains('playSosAlarm')));

      // Closing SOS via resolved emits stopSosAlarm and never playSosAlarm.
      sirenCalls.clear();
      liveRepo.emitAll([
        _makeSos(
          id: 'sos-siren-live',
          reporterId: 'res-1',
          status: SosStatus.resolved,
          resolutionNote: 'Aman terkendali.',
        ),
      ]);
      await tester.pumpAndSettle();
      expect(sirenCalls, ['stopSosAlarm']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SosTrackerMapCard renders distinct SOS and responder markers and safely moves camera on SosEvent coordinate updates in Light and Dark mode',
    (tester) async {
      final officerMembership = _membership(SiteRole.officer, 'off-1');
      final responderReading = LocationReading(
        latitude: -6.2012,
        longitude: 106.8180,
        accuracyMeters: 6.0,
        isMocked: false,
        capturedAtUtc: DateTime.utc(2026, 4, 21, 15, 0),
        monotonicMs: 1200,
      );

      for (final mode in <(String, ThemeData)>[
        ('Light', AppTheme.light()),
        ('Dark', AppTheme.dark()),
      ]) {
        final liveRepo = _LiveSosRepository(
          initialEvents: [
            _makeSos(
              id: 'sos-map-live',
              reporterId: 'res-1',
              status: SosStatus.open,
              latitude: -6.2005,
              longitude: 106.8171,
            ),
          ],
        );
        addTearDown(liveRepo.close);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              activeMembershipProvider.overrideWithValue(officerMembership),
              sosRepositoryProvider.overrideWithValue(liveRepo),
              liveLocationProvider.overrideWith(
                (ref) => Stream.value(responderReading),
              ),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              theme: mode.$2,
              home: const SosDetailTrackerScreen(sosId: 'sos-map-live'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SosTrackerMapCard), findsOneWidget, reason: mode.$1);
        expect(
          find.byKey(const ValueKey<String>('sos_tracker_sos_marker')),
          findsOneWidget,
          reason: mode.$1,
        );
        expect(
          find.byKey(const ValueKey<String>('sos_tracker_responder_marker')),
          findsOneWidget,
          reason: mode.$1,
        );
        expect(find.byIcon(Icons.emergency_rounded), findsOneWidget);
        expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
        expect(
          find.textContaining('Jarak Anda ke lokasi darurat:'),
          findsOneWidget,
          reason: mode.$1,
        );

        final mapWidget = tester.widget<FlutterMap>(find.byType(FlutterMap));
        final controller = mapWidget.mapController!;
        expect(controller.camera.center.latitude, closeTo(-6.2005, 1e-4));
        expect(controller.camera.center.longitude, closeTo(106.8171, 1e-4));

        // Emit updated SOS coordinates and verify camera moves smoothly without exceptions.
        liveRepo.emitAll([
          _makeSos(
            id: 'sos-map-live',
            reporterId: 'res-1',
            status: SosStatus.open,
            latitude: -6.2038,
            longitude: 106.8215,
          ),
        ]);
        await tester.pumpAndSettle();

        expect(
          controller.camera.center.latitude,
          closeTo(-6.2038, 1e-4),
          reason: mode.$1,
        );
        expect(
          controller.camera.center.longitude,
          closeTo(106.8215, 1e-4),
          reason: mode.$1,
        );
        expect(tester.takeException(), isNull, reason: mode.$1);

        // Close SOS so active refresh timer cancels cleanly before next loop iteration.
        liveRepo.emitAll([
          _makeSos(
            id: 'sos-map-live',
            reporterId: 'res-1',
            status: SosStatus.resolved,
            latitude: -6.2038,
            longitude: 106.8215,
            resolutionNote: 'Selesai',
          ),
        ]);
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'SharedTimelineHomeScreen SOS trigger acquires active GPS when liveLocationProvider was not watched and appends fallback notice only when GPS is unavailable',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final residentMembership = _membership(SiteRole.resident, 'res-1');

      // Scenario 1: liveLocationProvider was NEVER watched and initState warmUp sees denied
      // permission (no prompt on home mount). Holding SOS actively invokes getCurrentReading()
      // and sends true GPS coordinates instead of site.centerLat / site.centerLng.
      final activeGpsAdapter = _TestSosLocationAdapter(
        serviceEnabled: true,
        permission: LocationPermission.denied,
        requestedPermission: LocationPermission.whileInUse,
        positionToReturn: Position(
          latitude: -6.91474,
          longitude: 107.60981,
          timestamp: DateTime.utc(2026, 4, 21, 15, 0),
          accuracy: 8.5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
          isMocked: false,
        ),
      );
      final sosRepoWithGps = _FakeSosRepository();
      final routerWithGps = GoRouter(
        initialLocation: AppRoutes.residentHome,
        routes: [
          GoRoute(
            path: AppRoutes.residentHome,
            builder: (_, _) => Scaffold(
              body: SharedTimelineHomeScreen(
                activeMembership: residentMembership,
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
      addTearDown(routerWithGps.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'res-1', email: 'warga@ronda.id'),
                [residentMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(residentMembership),
            sosRepositoryProvider.overrideWithValue(sosRepoWithGps),
            locationServiceProvider.overrideWithValue(
              LocationService(adapter: activeGpsAdapter),
            ),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            emptyHouseWatchesProvider('site-1').overrideWith(
              (ref) => Stream.value(const <EmptyHouseWatch>[]),
            ),
            incidentReportsProvider(
              const ReportQueryKey(siteId: 'site-1'),
            ).overrideWith((ref) => Stream.value(const <IncidentReport>[])),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: routerWithGps,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Passive initState warmup must never call requestPermission or getCurrentPosition while denied.
      expect(activeGpsAdapter.requestPermissionCalls, 0);
      expect(activeGpsAdapter.getCurrentPositionCalls, 0);

      await tester.ensureVisible(find.text('SOS DARURAT'));
      await tester.pumpAndSettle();
      final gesture1 = await tester.startGesture(
        tester.getCenter(find.text('SOS DARURAT')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture1.up();
      await tester.pumpAndSettle();

      expect(activeGpsAdapter.getCurrentPositionCalls, greaterThanOrEqualTo(1));
      expect(sosRepoWithGps.triggerCalls, 1);
      expect(sosRepoWithGps.lastTriggeredLatitude, closeTo(-6.91474, 1e-6));
      expect(sosRepoWithGps.lastTriggeredLongitude, closeTo(107.60981, 1e-6));
      expect(sosRepoWithGps.lastTriggeredAddressNote, 'Blok C4');
      expect(
        sosRepoWithGps.lastTriggeredAddressNote,
        isNot(contains('GPS pelapor tidak aktif')),
      );

      // Close SOS so tracker polling cancels cleanly before Scenario 2.
      sosRepoWithGps.setEvents([
        _makeSos(
          id: 'sos-new-1',
          reporterId: 'res-1',
          status: SosStatus.resolved,
          resolutionNote: 'Selesai',
        ),
      ]);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Scenario 2: GPS completely disabled with no lastKnownPosition falls back to site center
      // and appends "(GPS pelapor tidak aktif)" to addressNote.
      final disabledGpsAdapter = _TestSosLocationAdapter(
        serviceEnabled: false,
        permission: LocationPermission.denied,
        requestedPermission: LocationPermission.denied,
      );
      final sosRepoFallback = _FakeSosRepository();
      final routerFallback = GoRouter(
        initialLocation: AppRoutes.residentHome,
        routes: [
          GoRoute(
            path: AppRoutes.residentHome,
            builder: (_, _) => Scaffold(
              body: SharedTimelineHomeScreen(
                activeMembership: residentMembership,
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
      addTearDown(routerFallback.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(
              _StubAuthSiteRepo(
                const AuthSessionUser(id: 'res-1', email: 'warga@ronda.id'),
                [residentMembership],
              ),
            ),
            activeMembershipProvider.overrideWithValue(residentMembership),
            sosRepositoryProvider.overrideWithValue(sosRepoFallback),
            locationServiceProvider.overrideWithValue(
              LocationService(adapter: disabledGpsAdapter),
            ),
            siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                .overrideWith((ref) => Stream.value(const [])),
            sitePatrolSummaryProvider('site-1').overrideWith(
              (ref) async => const <String, CheckpointPatrolSummary>{},
            ),
            emptyHouseWatchesProvider('site-1').overrideWith(
              (ref) => Stream.value(const <EmptyHouseWatch>[]),
            ),
            incidentReportsProvider(
              const ReportQueryKey(siteId: 'site-1'),
            ).overrideWith((ref) => Stream.value(const <IncidentReport>[])),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: routerFallback,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('SOS DARURAT'));
      await tester.pumpAndSettle();
      final gesture2 = await tester.startGesture(
        tester.getCenter(find.text('SOS DARURAT')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture2.up();
      await tester.pumpAndSettle();

      expect(sosRepoFallback.triggerCalls, 1);
      expect(sosRepoFallback.lastTriggeredLatitude, closeTo(-6.2, 1e-6));
      expect(sosRepoFallback.lastTriggeredLongitude, closeTo(106.8166, 1e-6));
      expect(
        sosRepoFallback.lastTriggeredAddressNote,
        'Blok C4 (GPS pelapor tidak aktif)',
      );

      // Resolve SOS so tracker timer stops cleanly.
      sosRepoFallback.setEvents([
        _makeSos(
          id: 'sos-new-1',
          reporterId: 'res-1',
          status: SosStatus.resolved,
          resolutionNote: 'Selesai',
        ),
      ]);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SosDetailTrackerScreen separates self-reported Staff caller UX from fellow Staff responder UX',
    (tester) async {
      final selfSos = SosEvent(
        id: 'sos-self-staff',
        siteId: 'site-1',
        reporterId: 'off-1',
        category: SosCategory.pencurian,
        tier: SosTier.regu,
        broadcastRadiusMeters: 200,
        latitude: -6.2005,
        longitude: 106.8171,
        addressNote: 'Pos Gerbang Barat',
        note: 'Butuh bantuan regu segera.',
        status: SosStatus.open,
        triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
        reporterName: 'Petugas Jaga A',
      );

      // 1. Self-reported Officer sees caller callout + cancel + broadcast + separated self-handling fallback.
      final selfRepo = _FakeSosRepository(initialEvents: [selfSos]);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(
              _membership(SiteRole.officer, 'off-1'),
            ),
            sosRepositoryProvider.overrideWithValue(selfRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SosDetailTrackerScreen(sosId: 'sos-self-staff'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selfScrollable = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Tangani / Selesaikan Sendiri'),
        180,
        scrollable: selfScrollable,
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Sinyal darurat Anda telah dikirim ke rekan petugas jaga dan pengurus wilayah.',
        ),
        findsOneWidget,
      );
      expect(find.text('Batalkan Panggilan Darurat'), findsOneWidget);
      expect(find.text('Siarkan ke Warga 200 m'), findsOneWidget);
      expect(find.text('Tangani / Selesaikan Sendiri'), findsOneWidget);
      expect(find.text('Tanggapi & Menuju Lokasi'), findsNothing);

      // Self-handling fallback opens SosResolveDialog and resolves cleanly.
      await tester.tap(find.text('Tangani / Selesaikan Sendiri'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Situasi sudah diamankan oleh regu sendiri.',
      );
      await tester.tap(find.text('Tandai Selesai'));
      await tester.pumpAndSettle();
      expect(selfRepo.resolveCalls, 1);

      // 2. Fellow Officer (reporterId != currentUserId) sees primary responder controls.
      final fellowRepo = _FakeSosRepository(initialEvents: [selfSos]);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            activeMembershipProvider.overrideWithValue(
              _membership(SiteRole.officer, 'off-2'),
            ),
            sosRepositoryProvider.overrideWithValue(fellowRepo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SosDetailTrackerScreen(sosId: 'sos-self-staff'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fellowScrollable = find
          .descendant(
            of: find.byType(SosDetailTrackerScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Tanggapi & Menuju Lokasi'),
        180,
        scrollable: fellowScrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('Tanggapi & Menuju Lokasi'), findsOneWidget);
      expect(find.text('Tangani / Selesaikan Sendiri'), findsNothing);
      expect(
        find.text(
          'Sinyal darurat Anda telah dikirim ke rekan petugas jaga dan pengurus wilayah.',
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _TestSosLocationAdapter implements LocationAdapter {
  _TestSosLocationAdapter({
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

class _MutableAuthSiteRepo extends UnconfiguredAuthSiteRepository {
  final StreamController<AuthSessionUser?> _controller =
      StreamController<AuthSessionUser?>.broadcast();
  AuthSessionUser? _user;

  void emitUser(AuthSessionUser? user) {
    _user = user;
    if (!_controller.isClosed) {
      _controller.add(user);
    }
  }

  @override
  AuthSessionUser? get currentUser => _user;

  @override
  Stream<AuthSessionUser?> watchAuthState() => _controller.stream;

  Future<void> dispose() => _controller.close();
}

SosEvent _makeSos({
  required String id,
  required String reporterId,
  SosCategory category = SosCategory.kebakaran,
  SosTier tier = SosTier.regu,
  SosStatus status = SosStatus.open,
  double latitude = -6.2005,
  double longitude = 106.8171,
  DateTime? escalatedAt,
  DateTime? broadcastToResidentsAt,
  String? responderName,
  String? resolutionNote,
  String? cancelReason,
}) => SosEvent(
  id: id,
  siteId: 'site-1',
  reporterId: reporterId,
  category: category,
  tier: tier,
  broadcastRadiusMeters: 200,
  broadcastToResidentsAt: broadcastToResidentsAt,
  latitude: latitude,
  longitude: longitude,
  addressNote: 'Blok C4 No. 12',
  note: 'Asap tebal dari gardu samping rumah.',
  status: status,
  triggeredAt: DateTime.utc(2026, 4, 21, 15, 0),
  escalatedAt: escalatedAt,
  responderId: responderName != null ? 'off-2' : null,
  acknowledgedAt:
      status == SosStatus.acknowledged ||
          status == SosStatus.onScene ||
          status == SosStatus.resolved
      ? DateTime.utc(2026, 4, 21, 15, 1)
      : null,
  onSceneAt: status == SosStatus.onScene || status == SosStatus.resolved
      ? DateTime.utc(2026, 4, 21, 15, 3)
      : null,
  resolvedAt:
      status == SosStatus.resolved || status == SosStatus.cancelledFalseAlarm
      ? DateTime.utc(2026, 4, 21, 15, 10)
      : null,
  resolutionNote: resolutionNote,
  cancelReason: cancelReason,
  reporterName: 'Warga Blok C4',
  responderName: responderName,
);

class _LiveSosRepository extends _FakeSosRepository {
  _LiveSosRepository({super.initialEvents});

  final StreamController<List<SosEvent>> _activeController =
      StreamController<List<SosEvent>>.broadcast();
  final StreamController<List<SosEvent>> _historyController =
      StreamController<List<SosEvent>>.broadcast();

  void emitAll(List<SosEvent> events) {
    setEvents(events);
    if (!_activeController.isClosed) {
      _activeController.add(
        events.where((e) => e.siteId == 'site-1' && e.isActive).toList(),
      );
    }
    if (!_historyController.isClosed) {
      _historyController.add(
        events.where((e) => e.siteId == 'site-1').toList(),
      );
    }
  }

  @override
  Stream<List<SosEvent>> watchActiveSos(String siteId) async* {
    watchActiveCalls += 1;
    yield _events.where((e) => e.siteId == siteId && e.isActive).toList();
    yield* _activeController.stream;
  }

  @override
  Stream<List<SosEvent>> watchSosHistory(String siteId, {int limit = 50}) async* {
    watchHistoryCalls += 1;
    yield _events.where((e) => e.siteId == siteId).toList();
    yield* _historyController.stream;
  }

  Future<void> close() async {
    await _activeController.close();
    await _historyController.close();
  }
}

class _CountingScheduleRepository extends UnconfiguredScheduleRepository {
  int watchSchedulesCalls = 0;

  @override
  Stream<List<PatrolSchedule>> watchSchedules({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    watchSchedulesCalls += 1;
    return Stream.value(const <PatrolSchedule>[]);
  }
}
