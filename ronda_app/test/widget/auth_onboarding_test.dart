import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:ronda_app/app.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/data/local/user_site_preferences_dao.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/data/services/push_notification_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/repositories/auth_site_repository.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/admin/site_members_settings_screen.dart';
import 'package:ronda_app/presentation/admin/site_operational_settings_sheet.dart';
import 'package:ronda_app/presentation/auth/create_site_screen.dart';
import 'package:ronda_app/presentation/auth/site_onboarding_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/checkin/offline_queue_sheet.dart';
import 'package:ronda_app/presentation/profile/unified_profile_tab.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/shared/site_quick_switcher_sheet.dart';
import 'package:ronda_app/presentation/shared/v3_floating_pill_dock.dart';
import 'package:ronda_app/presentation/shared/v3_round_bar_chart.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

class FakeAuthSiteRepository implements AuthSiteRepository {
  FakeAuthSiteRepository({
    AuthSessionUser? initialUser,
    UserProfile? initialProfile,
    List<SiteMembershipWithSite>? initialSites,
    Map<String, List<SiteMemberDetail>>? initialMembersBySite,
    List<NearbySiteSummary>? nearbySites,
    this.joinReturnsPending = true,
    Map<String, String>? userIdByEmail,
  }) : _currentUser = initialUser,
       _profile = initialProfile,
       _mySites = List<SiteMembershipWithSite>.from(
         initialSites ?? const <SiteMembershipWithSite>[],
       ),
       _membersBySite = Map<String, List<SiteMemberDetail>>.from(
         initialMembersBySite ?? const <String, List<SiteMemberDetail>>{},
       ),
       _nearbySites = List<NearbySiteSummary>.from(
         nearbySites ?? const <NearbySiteSummary>[],
       ),
       _userIdByEmail = Map<String, String>.from(
         userIdByEmail ?? const <String, String>{},
       );

  final _authController = StreamController<AuthSessionUser?>.broadcast();
  final _membersControllers =
      <String, StreamController<List<SiteMemberDetail>>>{};
  final Map<String, String> _userIdByEmail;

  AuthSessionUser? _currentUser;
  UserProfile? _profile;
  final List<SiteMembershipWithSite> _mySites;
  final Map<String, List<SiteMemberDetail>> _membersBySite;
  final List<NearbySiteSummary> _nearbySites;
  bool joinReturnsPending;

  final List<String> passwordResetEmails = <String>[];
  int deleteAccountCalls = 0;
  int updateSettingsCalls = 0;
  int approveMemberCalls = 0;
  SiteRole? lastApprovedRole;

  void dispose() {
    _authController.close();
    for (final controller in _membersControllers.values) {
      controller.close();
    }
  }

  @override
  AuthSessionUser? get currentUser => _currentUser;

  @override
  Stream<AuthSessionUser?> watchAuthState() => _authController.stream;

  @override
  Future<AuthSessionUser> signIn({
    required String email,
    required String password,
  }) async {
    if (password == 'wrong') {
      throw const AuthFailure(message: 'Email atau kata sandi salah.');
    }
    final resolvedUserId = _userIdByEmail[email.trim().toLowerCase()] ?? 'user-1';
    _currentUser = AuthSessionUser(id: resolvedUserId, email: email);
    _profile ??= UserProfile(
      id: resolvedUserId,
      fullName: 'Pengguna Uji',
      phoneWhatsapp: '081234567890',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    _authController.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<AuthSessionUser> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phoneWhatsapp,
  }) async {
    _currentUser = AuthSessionUser(id: 'user-new', email: email);
    _profile = UserProfile(
      id: 'user-new',
      fullName: fullName,
      phoneWhatsapp: phoneWhatsapp,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    _authController.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _authController.add(null);
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    passwordResetEmails.add(email);
  }

  @override
  Future<void> deleteMyAccount() async {
    deleteAccountCalls++;
    _currentUser = null;
    _mySites.clear();
    _authController.add(null);
  }

  @override
  Future<List<NearbySiteSummary>> findNearbyActiveSites({
    required double latitude,
    required double longitude,
    double radiusMeters = 1000,
  }) async => List<NearbySiteSummary>.unmodifiable(_nearbySites);

  @override
  Future<UserProfile?> fetchMyProfile() async => _profile;

  @override
  Future<UserProfile> updateMyProfile({
    required String fullName,
    required String phoneWhatsapp,
  }) async {
    _profile = UserProfile(
      id: _currentUser!.id,
      fullName: fullName,
      phoneWhatsapp: phoneWhatsapp,
      defaultSiteId: _profile?.defaultSiteId,
      createdAt: _profile?.createdAt ?? DateTime.utc(2026, 1, 1),
    );
    return _profile!;
  }

  @override
  Future<UserProfile> setMyDefaultSite(String? siteId) async {
    final userId = _currentUser?.id ?? _profile?.id ?? 'user-1';
    final normalized = siteId?.trim();
    final effectiveSiteId =
        normalized != null && normalized.isNotEmpty ? normalized : null;
    final base =
        _profile ??
        UserProfile(
          id: userId,
          fullName: 'Pengguna Uji',
          phoneWhatsapp: '081234567890',
          createdAt: DateTime.utc(2026, 1, 1),
        );
    _profile = effectiveSiteId == null
        ? base.copyWith(clearDefaultSite: true)
        : base.copyWith(defaultSiteId: effectiveSiteId);
    return _profile!;
  }

  @override
  Future<List<SiteMembershipWithSite>> listMySites() async =>
      List<SiteMembershipWithSite>.unmodifiable(_mySites);

  @override
  Future<Site> createSite({
    required String name,
    required SiteType siteType,
    String addressSummary = '',
    required double centerLat,
    required double centerLng,
    int defaultGeofenceMeters = 30,
  }) async {
    final site = Site(
      id: 'site-${_mySites.length + 1}',
      name: name,
      siteType: siteType,
      addressSummary: addressSummary,
      inviteCode: 'RD88K2M1',
      requireJoinApproval: true,
      centerLat: centerLat,
      centerLng: centerLng,
      defaultGeofenceMeters: defaultGeofenceMeters,
      sosEscalationMinutes: 3,
      createdBy: _currentUser!.id,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final membership = SiteMembership(
      id: 'mem-${_mySites.length + 1}',
      siteId: site.id,
      userId: _currentUser!.id,
      role: SiteRole.admin,
      status: MembershipStatus.active,
      unitAddress: '',
      joinedAt: DateTime.utc(2026, 1, 1),
    );
    _mySites.add(SiteMembershipWithSite(membership: membership, site: site));
    return site;
  }

  @override
  Future<SiteMembership> joinSiteByCode({
    required String inviteCode,
    String unitAddress = '',
  }) async {
    if (inviteCode.toUpperCase() != 'MELATI01') {
      throw const NotFoundFailure(message: 'Kode undangan tidak ditemukan.');
    }
    final site = _sampleSite(id: 'site-join', name: 'Perumahan Melati');
    final membership = SiteMembership(
      id: 'mem-join',
      siteId: site.id,
      userId: _currentUser!.id,
      role: SiteRole.resident,
      status: joinReturnsPending
          ? MembershipStatus.pending
          : MembershipStatus.active,
      unitAddress: unitAddress,
      joinedAt: DateTime.utc(2026, 1, 1),
    );
    _mySites.add(SiteMembershipWithSite(membership: membership, site: site));
    return membership;
  }

  @override
  Future<Site> updateSiteSettings({
    required String siteId,
    String? name,
    SiteType? siteType,
    String? addressSummary,
    bool? requireJoinApproval,
    double? centerLat,
    double? centerLng,
    int? defaultGeofenceMeters,
    int? sosEscalationMinutes,
    int? normalRoundMinutes,
    int? peakNightStartHour,
    int? peakNightEndHour,
    int? peakRoundMinutes,
  }) async {
    updateSettingsCalls++;
    final index = _mySites.indexWhere((e) => e.site.id == siteId);
    final updated = _mySites[index].site.copyWith(
      name: name,
      siteType: siteType,
      addressSummary: addressSummary,
      requireJoinApproval: requireJoinApproval,
      centerLat: centerLat,
      centerLng: centerLng,
      defaultGeofenceMeters: defaultGeofenceMeters,
      sosEscalationMinutes: sosEscalationMinutes,
      normalRoundMinutes: normalRoundMinutes,
      peakNightStartHour: peakNightStartHour,
      peakNightEndHour: peakNightEndHour,
      peakRoundMinutes: peakRoundMinutes,
    );
    _mySites[index] = SiteMembershipWithSite(
      membership: _mySites[index].membership,
      site: updated,
    );
    return updated;
  }

  @override
  Future<Site> regenerateInviteCode(String siteId) async {
    final index = _mySites.indexWhere((e) => e.site.id == siteId);
    final updated = _mySites[index].site.copyWith(inviteCode: 'NEW99881');
    _mySites[index] = SiteMembershipWithSite(
      membership: _mySites[index].membership,
      site: updated,
    );
    return updated;
  }

  @override
  Future<SiteMembership> updateMyUnitAddress({
    required String siteId,
    required String unitAddress,
  }) async {
    final index = _mySites.indexWhere((e) => e.site.id == siteId);
    final updated = _mySites[index].membership.copyWith(
      unitAddress: unitAddress,
    );
    _mySites[index] = SiteMembershipWithSite(
      membership: updated,
      site: _mySites[index].site,
    );
    return updated;
  }

  @override
  Stream<List<SiteMemberDetail>> watchSiteMembers(String siteId) async* {
    yield List<SiteMemberDetail>.unmodifiable(
      _membersBySite[siteId] ?? const <SiteMemberDetail>[],
    );
    final controller = _membersControllers.putIfAbsent(
      siteId,
      () => StreamController<List<SiteMemberDetail>>.broadcast(),
    );
    yield* controller.stream;
  }

  @override
  Future<SiteMembership> updateMember({
    required String membershipId,
    SiteRole? role,
    MembershipStatus? status,
  }) async {
    if (status == MembershipStatus.active) {
      approveMemberCalls++;
      lastApprovedRole = role;
    }
    for (final entry in _membersBySite.entries) {
      final list = entry.value;
      final index = list.indexWhere((m) => m.membership.id == membershipId);
      if (index != -1) {
        final updatedMembership = list[index].membership.copyWith(
          role: role,
          status: status,
        );
        final updatedList = List<SiteMemberDetail>.from(list);
        updatedList[index] = SiteMemberDetail(
          membership: updatedMembership,
          profile: list[index].profile,
        );
        _membersBySite[entry.key] = updatedList;
        _membersControllers[entry.key]?.add(updatedList);
        return updatedMembership;
      }
    }
    throw const NotFoundFailure(message: 'Anggota tidak ditemukan.');
  }

  @override
  Future<void> removeMember(String membershipId) async {
    for (final entry in _membersBySite.entries) {
      final updatedList = entry.value
          .where((m) => m.membership.id != membershipId)
          .toList();
      _membersBySite[entry.key] = updatedList;
      _membersControllers[entry.key]?.add(updatedList);
    }
  }
}

Site _sampleSite({String id = 'site-1', String name = 'Klaster Flamboyan'}) {
  return Site(
    id: id,
    name: name,
    siteType: SiteType.klaster,
    addressSummary: 'Surabaya Timur',
    inviteCode: 'MELATI01',
    requireJoinApproval: true,
    centerLat: -7.28251,
    centerLng: 112.79548,
    defaultGeofenceMeters: 30,
    sosEscalationMinutes: 3,
    createdBy: 'user-admin',
    createdAt: DateTime.utc(2026, 1, 1),
  );
}

SiteMembershipWithSite _membershipWithSite({
  required SiteRole role,
  MembershipStatus status = MembershipStatus.active,
  String siteId = 'site-1',
  String siteName = 'Klaster Flamboyan',
  String userId = 'user-1',
}) {
  return SiteMembershipWithSite(
    membership: SiteMembership(
      id: 'mem-$siteId-$userId',
      siteId: siteId,
      userId: userId,
      role: role,
      status: status,
      unitAddress: 'Blok A No. 4',
      joinedAt: DateTime.utc(2026, 1, 1),
    ),
    site: _sampleSite(id: siteId, name: siteName),
  );
}

Checkpoint _sampleCheckpoint() => Checkpoint(
  id: 'cp-1',
  siteId: 'site-1',
  code: 'POS-01',
  name: 'Gerbang Utama',
  description: 'Akses masuk utama',
  latitude: -7.28251,
  longitude: 112.79548,
  radiusMeters: 30,
  sortOrder: 1,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 1, 1),
);

void main() {
  Future<void> setViewport(
    WidgetTester tester, {
    required double width,
    required double height,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('V3 resolveAppRedirect Base Warga & RBAC guards', () {
    final adminSite = _membershipWithSite(role: SiteRole.admin);
    final officerSite = _membershipWithSite(role: SiteRole.officer);
    final residentSite = _membershipWithSite(role: SiteRole.resident);

    test('redirects unauthenticated users to /login except /register', () {
      expect(
        resolveAppRedirect(
          location: AppRoutes.adminHome,
          isAuthLoading: false,
          isAuthenticated: false,
          isSitesLoading: false,
          activeMembership: null,
          hasPendingMembership: false,
        ),
        AppRoutes.login,
      );
      expect(
        resolveAppRedirect(
          location: AppRoutes.register,
          isAuthLoading: false,
          isAuthenticated: false,
          isSitesLoading: false,
          activeMembership: null,
          hasPendingMembership: false,
        ),
        isNull,
      );
    });

    test(
      'routes unregistered and pending-only users directly into Base Warga (/resident)',
      () {
        expect(
          resolveAppRedirect(
            location: AppRoutes.login,
            isAuthLoading: false,
            isAuthenticated: true,
            isSitesLoading: false,
            activeMembership: null,
            hasPendingMembership: false,
          ),
          AppRoutes.residentHome,
        );
        expect(
          resolveAppRedirect(
            location: AppRoutes.pendingApproval,
            isAuthLoading: false,
            isAuthenticated: true,
            isSitesLoading: false,
            activeMembership: null,
            hasPendingMembership: true,
          ),
          AppRoutes.residentHome,
        );
        expect(
          resolveAppRedirect(
            location: AppRoutes.residentHome,
            isAuthLoading: false,
            isAuthenticated: true,
            isSitesLoading: false,
            activeMembership: null,
            hasPendingMembership: false,
          ),
          isNull,
        );
        expect(
          resolveAppRedirect(
            location: AppRoutes.createSite,
            isAuthLoading: false,
            isAuthenticated: true,
            isSitesLoading: false,
            activeMembership: null,
            hasPendingMembership: false,
          ),
          isNull,
        );
      },
    );

    test('enforces strict role shell isolation and SOS deep-link guard', () {
      expect(
        resolveAppRedirect(
          location: AppRoutes.adminHome,
          isAuthLoading: false,
          isAuthenticated: true,
          isSitesLoading: false,
          activeMembership: residentSite,
          hasPendingMembership: false,
        ),
        AppRoutes.residentHome,
      );
      expect(
        resolveAppRedirect(
          location: AppRoutes.residentHome,
          isAuthLoading: false,
          isAuthenticated: true,
          isSitesLoading: false,
          activeMembership: officerSite,
          hasPendingMembership: false,
        ),
        AppRoutes.officerHome,
      );
      expect(
        resolveAppRedirect(
          location: AppRoutes.adminHome,
          isAuthLoading: false,
          isAuthenticated: true,
          isSitesLoading: false,
          activeMembership: adminSite,
          hasPendingMembership: false,
        ),
        isNull,
      );
      expect(
        resolveAppRedirect(
          location: AppRoutes.sosDetail('sos-42'),
          isAuthLoading: false,
          isAuthenticated: true,
          isSitesLoading: false,
          activeMembership: officerSite,
          hasPendingMembership: false,
        ),
        isNull,
      );
      expect(
        resolveAppRedirect(
          location: AppRoutes.sosDetail('sos-42'),
          isAuthLoading: false,
          isAuthenticated: true,
          isSitesLoading: false,
          activeMembership: null,
          hasPendingMembership: true,
        ),
        AppRoutes.residentHome,
      );
    });
  });

  group('V3 Auth, Forgot Password, Base Warga Unregistered & Delete Account', () {
    testWidgets(
      'LoginScreen opens ForgotPasswordSheet and calls sendPasswordResetEmail',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final repo = FakeAuthSiteRepository();
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Lupa kata sandi?'), findsOneWidget);
        await tester.tap(find.text('Lupa kata sandi?'));
        await tester.pumpAndSettle();

        expect(find.text('Atur Ulang Kata Sandi'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email Terdaftar'),
          'warga@ronda.id',
        );
        await tester.tap(find.text('Kirim Tautan Atur Ulang'));
        await tester.pumpAndSettle();

        expect(repo.passwordResetEmails, ['warga@ronda.id']);
        expect(
          find.textContaining('Tautan atur ulang kata sandi telah dikirim'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'newly registered user lands directly in Base Warga (no onboarding wall), sees 1km hero, and creates site into Admin shell',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final repo = FakeAuthSiteRepository(
          nearbySites: const [
            NearbySiteSummary(
              id: 'near-1',
              name: 'Perumahan Cendana',
              siteType: SiteType.perumahan,
              centerLat: -7.2575,
              centerLng: 112.7521,
              defaultGeofenceMeters: 30,
              distanceMeters: 240,
            ),
          ],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Daftar Akun Baru'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama Lengkap'),
          'Budi Santoso',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nomor WhatsApp'),
          '081234567890',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'budi@ronda.id',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Kata Sandi'),
          'rahasia123',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Konfirmasi Kata Sandi'),
          'rahasia123',
        );

        await tester.ensureVisible(find.text('Buat Akun'));
        await tester.tap(find.text('Buat Akun'));
        await tester.pumpAndSettle();

        // Lands directly in Base Warga unified 4-tab dock without forced /onboarding wall.
        expect(find.byType(V3FloatingPillDock), findsOneWidget);
        expect(find.text('PANTAUAN SEKITAR 1 KM'), findsOneWidget);
        expect(
          find.text('1 wilayah ronda aktif dalam radius 1 km'),
          findsOneWidget,
        );
        expect(find.text('Gabung Wilayah'), findsOneWidget);
        expect(find.text('Buat Wilayah Baru'), findsOneWidget);

        await tester.tap(find.text('Buat Wilayah Baru'));
        await tester.pumpAndSettle();
        expect(find.text('Titik Pusat Peta Wilayah'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama Wilayah'),
          'Perumahan Melati Asri',
        );
        await tester.ensureVisible(find.text('Simpan & Buat Wilayah'));
        await tester.tap(find.text('Simpan & Buat Wilayah'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Perumahan Melati Asri'), findsOneWidget);
        expect(find.byType(V3FloatingPillDock), findsOneWidget);
        expect(find.text('Buka Tabel Audit Lengkap'), findsOneWidget);
      },
    );

    testWidgets(
      'joining pending site shows inline banner in Base Warga and Wilayah tab deletes account permanently',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'user-warga',
            email: 'warga@ronda.id',
          ),
          joinReturnsPending: true,
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Gabung Wilayah'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Kode Undangan'),
          'MELATI01',
        );
        await tester.tap(find.text('Ajukan Bergabung'));
        await tester.pumpAndSettle();

        expect(find.text('Menunggu Persetujuan Pengurus'), findsOneWidget);
        expect(find.textContaining('Perumahan Melati'), findsOneWidget);

        // Navigate to 4th dock tab (Profil) and run Google Play permanent account deletion flow.
        await tester.tap(find.byKey(const ValueKey<String>('dock-tab-profil')));
        await tester.pumpAndSettle();

        // Dismiss the join confirmation snackbar before scrolling to Hapus Akun Permanen.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        final profileScrollable = find
            .descendant(
              of: find.byType(UnifiedProfileTab),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Hapus Akun Permanen'),
          240,
          scrollable: profileScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hapus Akun Permanen'));
        await tester.pumpAndSettle();

        expect(find.text('Hapus Akun Permanen?'), findsOneWidget);
        await tester.tap(find.text('Ya, Hapus Akun Saya'));
        await tester.pumpAndSettle();

        expect(repo.deleteAccountCalls, 1);
        expect(find.text('Masuk ke Akun'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('V3 Uniform 4-Tab Dock, Tablet Rail & Shared Timeline Role States', () {
    for (final role in SiteRole.values) {
      testWidgets(
        'renders uniform 4-tab V3FloatingPillDock (<840dp) and NavigationRail (>=840dp) for ${role.value}',
        (tester) async {
          final repo = FakeAuthSiteRepository(
            initialUser: const AuthSessionUser(
              id: 'user-1',
              email: 'aktif@ronda.id',
            ),
            initialSites: [_membershipWithSite(role: role)],
          );
          addTearDown(repo.dispose);

          await setViewport(tester, width: 390, height: 844);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                authSiteRepositoryProvider.overrideWithValue(repo),
                mapNetworkTilesEnabledProvider.overrideWithValue(false),
              ],
              child: const RondaApp(themeModeOverride: ThemeMode.light),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(V3FloatingPillDock), findsOneWidget);
          expect(find.byType(NavigationRail), findsNothing);
          expect(find.text('Beranda'), findsOneWidget);
          expect(find.text('Peta'), findsNothing);
          expect(find.text('Jadwal'), findsNothing);
          expect(find.text('Profil'), findsNothing);
          for (final tabName in const ['beranda', 'peta', 'jadwal', 'profil']) {
            expect(
              find.byKey(ValueKey<String>('dock-tab-$tabName')),
              findsOneWidget,
            );
          }

          await setViewport(tester, width: 900, height: 800);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                authSiteRepositoryProvider.overrideWithValue(repo),
                mapNetworkTilesEnabledProvider.overrideWithValue(false),
              ],
              child: const RondaApp(themeModeOverride: ThemeMode.dark),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(NavigationRail), findsOneWidget);
          expect(find.byType(V3FloatingPillDock), findsNothing);
          for (final label in const ['Beranda', 'Peta', 'Jadwal', 'Profil']) {
            expect(find.text(label), findsOneWidget);
          }
        },
      );
    }

    testWidgets(
      'Warga Aktif Shared Timeline stays aggregate-only (never leaks POS-01) and masks anonymous reports',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'res-1',
            email: 'warga@ronda.id',
          ),
          initialSites: [
            _membershipWithSite(role: SiteRole.resident, userId: 'res-1'),
          ],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
              incidentReportsProvider(const ReportQueryKey(siteId: 'site-1'))
                  .overrideWith(
                    (ref) => Stream.value([
                      IncidentReport(
                        id: 'rep-1',
                        siteId: 'site-1',
                        reporterId: 'other-user',
                        category: IncidentCategory.lampuMati,
                        title: 'Lampu Gang 3 Padam',
                        description: 'Gelap sejak pukul 19:00',
                        photoPath: '',
                        latitude: -7.28,
                        longitude: 112.79,
                        status: IncidentStatus.open,
                        isAnonymous: true,
                        reporterName: 'Rahasia Warga',
                        createdAt: DateTime.utc(2026, 4, 21),
                        updatedAt: DateTime.utc(2026, 4, 21),
                      ),
                    ]),
                  ),
            ],
            child: const RondaApp(themeModeOverride: ThemeMode.dark),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bantuan Darurat Wilayah'), findsOneWidget);
        expect(find.text('Laporan Lingkungan'), findsOneWidget);
        expect(find.text('Titip Rumah / Mudik'), findsOneWidget);
        expect(find.text('POS-01'), findsNothing);
        expect(find.text('Lampu Gang 3 Padam'), findsOneWidget);
        expect(find.text('Dilaporkan oleh Warga (Anonim)'), findsOneWidget);
        expect(find.textContaining('Rahasia Warga'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Petugas Aktif Shared Timeline exposes 1-thumb Pindai Pos Terdekat CTA and expanded checklist with self vs peer labels',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final nowUtc = DateTime.utc(2026, 4, 21, 18, 15);
        final activeShift = PatrolSchedule(
          id: 'sch-off-active',
          siteId: 'site-1',
          officerId: 'off-1',
          shiftName: 'Shift Malam',
          shiftDate: DateTime.utc(2026, 4, 21),
          startsAt: DateTime.utc(2026, 4, 21, 15, 0),
          endsAt: DateTime.utc(2026, 4, 21, 23, 0),
          status: ScheduleStatus.scheduled,
          createdAt: DateTime.utc(2026, 4, 20),
        );
        final cp1 = _sampleCheckpoint();
        final cp2 = Checkpoint(
          id: 'cp-2',
          siteId: 'site-1',
          code: 'POS-02',
          name: 'Pos Timur',
          description: 'Sisi timur klaster',
          latitude: -7.28260,
          longitude: 112.79555,
          radiusMeters: 30,
          sortOrder: 2,
          qrTokenVersion: 1,
          isActive: true,
          createdAt: DateTime.utc(2026, 1, 1),
        );
        final cp3 = Checkpoint(
          id: 'cp-3',
          siteId: 'site-1',
          code: 'POS-03',
          name: 'Pos Barat',
          description: 'Sisi barat klaster',
          latitude: -7.28270,
          longitude: 112.79565,
          radiusMeters: 30,
          sortOrder: 3,
          qrTokenVersion: 1,
          isActive: true,
          createdAt: DateTime.utc(2026, 1, 1),
        );
        final selfCheckin = PatrolCheckin(
          id: 'chk-self',
          clientEventId: 'evt-self',
          siteId: 'site-1',
          checkpointId: 'cp-2',
          officerId: 'off-1',
          qrTokenVersionScanned: 1,
          photoPath: 'site-1/checkins/off-1/self.jpg',
          photoSha256: 'a' * 64,
          capturedAtClient: nowUtc.subtract(const Duration(minutes: 5)),
          syncedAtServer: nowUtc.subtract(const Duration(minutes: 5)),
          latitude: -7.28260,
          longitude: 112.79555,
          accuracyMeters: 10,
          distanceMeters: 3,
          isMocked: false,
          isOfflineSubmission: false,
          officerNote: '',
          autoStatus: AutoVerificationStatus.autoVerified,
          flagReasons: const [],
          effectiveStatus: EffectiveCheckinStatus.autoVerified,
          createdAt: nowUtc.subtract(const Duration(minutes: 5)),
        );
        final peerCheckin = PatrolCheckin(
          id: 'chk-peer',
          clientEventId: 'evt-peer',
          siteId: 'site-1',
          checkpointId: 'cp-3',
          officerId: 'off-2',
          qrTokenVersionScanned: 1,
          photoPath: 'site-1/checkins/off-2/peer.jpg',
          photoSha256: 'b' * 64,
          capturedAtClient: nowUtc.subtract(const Duration(minutes: 4)),
          syncedAtServer: nowUtc.subtract(const Duration(minutes: 4)),
          latitude: -7.28270,
          longitude: 112.79565,
          accuracyMeters: 10,
          distanceMeters: 3,
          isMocked: false,
          isOfflineSubmission: false,
          officerNote: '',
          autoStatus: AutoVerificationStatus.autoVerified,
          flagReasons: const [],
          effectiveStatus: EffectiveCheckinStatus.autoVerified,
          createdAt: nowUtc.subtract(const Duration(minutes: 4)),
        );
        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'off-1',
            email: 'petugas@ronda.id',
          ),
          initialSites: [
            _membershipWithSite(role: SiteRole.officer, userId: 'off-1'),
          ],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              scheduleClockProvider.overrideWithValue(() => nowUtc),
              siteMonthSchedulesProvider(
                ScheduleMonthKey(
                  siteId: 'site-1',
                  year: nowUtc.year,
                  month: nowUtc.month,
                ),
              ).overrideWith((ref) => Stream.value([activeShift])),
              checkinRepositoryProvider.overrideWithValue(
                _TestShiftCheckinsRepo([selfCheckin, peerCheckin]),
              ),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((ref) => Stream.value([cp1, cp2, cp3])),
            ],
            child: const RondaApp(themeModeOverride: ThemeMode.dark),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pindai Pos Terdekat'), findsOneWidget);
        expect(find.text('Panggilan Darurat SOS'), findsOneWidget);
        expect(find.text('Picu SOS'), findsOneWidget);
        expect(find.text('Laporan & Titip Rumah'), findsOneWidget);
        expect(find.text('Buku Mutasi'), findsOneWidget);
        expect(find.text('Gerbang Utama'), findsOneWidget);
        expect(find.text('Pindai'), findsOneWidget);
        expect(find.text('Selesai'), findsOneWidget);
        expect(find.text('Selesai oleh rekan'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Off-duty Officer renders Di Luar Jam Tugas Shift, hides scan CTAs and checklist, and keeps Crimson SOS hero when SOS is active',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final nowUtc = DateTime.utc(2026, 4, 21, 10, 0);
        final nextShift = PatrolSchedule(
          id: 'sch-next',
          siteId: 'site-1',
          officerId: 'off-1',
          shiftName: 'Shift Malam',
          shiftDate: DateTime.utc(2026, 4, 21),
          startsAt: DateTime.utc(2026, 4, 21, 15, 0),
          endsAt: DateTime.utc(2026, 4, 21, 23, 0),
          status: ScheduleStatus.scheduled,
          createdAt: DateTime.utc(2026, 4, 20),
        );
        final activeSos = SosEvent(
          id: 'sos-active-1',
          siteId: 'site-1',
          reporterId: 'warga-1',
          category: SosCategory.kebakaran,
          tier: SosTier.regu,
          broadcastRadiusMeters: 200,
          latitude: -7.28251,
          longitude: 112.79548,
          addressNote: 'Blok A No. 2',
          note: 'Asap tebal dari dapur.',
          status: SosStatus.open,
          triggeredAt: nowUtc.subtract(const Duration(minutes: 2)),
          reporterName: 'Pak Hendra',
        );
        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'off-1',
            email: 'petugas@ronda.id',
          ),
          initialSites: [
            _membershipWithSite(role: SiteRole.officer, userId: 'off-1'),
          ],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              scheduleClockProvider.overrideWithValue(() => nowUtc),
              siteMonthSchedulesProvider(
                ScheduleMonthKey(
                  siteId: 'site-1',
                  year: nowUtc.year,
                  month: nowUtc.month,
                ),
              ).overrideWith((ref) => Stream.value([nextShift])),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
              activeSosEventsProvider('site-1')
                  .overrideWith((ref) => Stream.value([activeSos])),
            ],
            child: const RondaApp(themeModeOverride: ThemeMode.light),
          ),
        );
        await tester.pumpAndSettle();

        // Crimson SOS hero remains available while scan CTA & checklist are strictly locked.
        expect(find.text('Tanggapi Darurat SOS'), findsOneWidget);
        expect(find.text('Pindai Pos Terdekat'), findsNothing);
        expect(find.text('Gerbang Utama'), findsNothing);
        expect(find.text('Di Luar Jam Tugas Shift'), findsOneWidget);
        expect(find.textContaining('Shift Malam'), findsOneWidget);
        expect(find.text('Lihat Jadwal Regu'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Completed-shift Officer renders Shift Jaga Telah Diselesaikan, hides scan CTAs, and preserves pendingOfflineCount banner',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final nowUtc = DateTime.utc(2026, 4, 21, 18, 0);
        final completedShift = PatrolSchedule(
          id: 'sch-done',
          siteId: 'site-1',
          officerId: 'off-1',
          shiftName: 'Shift Malam',
          shiftDate: DateTime.utc(2026, 4, 21),
          startsAt: DateTime.utc(2026, 4, 21, 15, 0),
          endsAt: DateTime.utc(2026, 4, 21, 23, 0),
          status: ScheduleStatus.completed,
          createdAt: DateTime.utc(2026, 4, 20),
          updatedAt: DateTime.utc(2026, 4, 21, 17, 50),
        );
        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'off-1',
            email: 'petugas@ronda.id',
          ),
          initialSites: [
            _membershipWithSite(role: SiteRole.officer, userId: 'off-1'),
          ],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              scheduleClockProvider.overrideWithValue(() => nowUtc),
              siteMonthSchedulesProvider(
                ScheduleMonthKey(
                  siteId: 'site-1',
                  year: nowUtc.year,
                  month: nowUtc.month,
                ),
              ).overrideWith((ref) => Stream.value([completedShift])),
              siteCheckpointsProvider((siteId: 'site-1', activeOnly: true))
                  .overrideWith((ref) => Stream.value([_sampleCheckpoint()])),
              pendingOfflineCountProvider('site-1')
                  .overrideWith((ref) => Stream.value(2)),
              pendingOfflineItemsProvider('site-1')
                  .overrideWith((ref) async => const <OfflineQueueItem>[]),
            ],
            child: const RondaApp(themeModeOverride: ThemeMode.dark),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pindai Pos Terdekat'), findsNothing);
        expect(find.text('Gerbang Utama'), findsNothing);
        expect(find.text('Shift Jaga Telah Diselesaikan'), findsOneWidget);
        expect(find.text('Lihat Jadwal & Buku Mutasi'), findsOneWidget);
        expect(
          find.textContaining('2 check-in tersimpan tanpa sinyal'),
          findsOneWidget,
        );

        final offlineBanner = find.textContaining(
          '2 check-in tersimpan tanpa sinyal',
        );
        await tester.ensureVisible(offlineBanner);
        await tester.pumpAndSettle();
        await tester.tap(offlineBanner);
        await tester.pumpAndSettle();
        expect(find.byType(OfflineQueueSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(OfflineQueueSheet))).pop();
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Lihat Jadwal & Buku Mutasi'));
        await tester.tap(find.text('Lihat Jadwal & Buku Mutasi'));
        await tester.pumpAndSettle();
        expect(find.text('Jadwal Regu'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Admin renders V3RoundBarChart, inline audit review, and approves pending member with initial role',
      (tester) async {
        await setViewport(tester, width: 412, height: 915);
        final pendingMember = SiteMemberDetail(
          membership: SiteMembership(
            id: 'mem-pending-1',
            siteId: 'site-1',
            userId: 'user-2',
            role: SiteRole.resident,
            status: MembershipStatus.pending,
            unitAddress: 'Blok E No. 3',
            joinedAt: DateTime.utc(2026, 1, 2),
          ),
          profile: UserProfile(
            id: 'user-2',
            fullName: 'Rina Wijaya',
            phoneWhatsapp: '081299998888',
            createdAt: DateTime.utc(2026, 1, 2),
          ),
        );

        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'user-1',
            email: 'admin@ronda.id',
          ),
          initialSites: [_membershipWithSite(role: SiteRole.admin)],
          initialMembersBySite: {
            'site-1': [pendingMember],
          },
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              auditQueueProvider(
                const AuditQueryParams(
                  siteId: 'site-1',
                  preset: AuditFilterPreset.flaggedReview,
                ),
              ).overrideWith(
                (ref) async => [
                  PatrolCheckin(
                    id: 'chk-1',
                    clientEventId: 'ev-1',
                    siteId: 'site-1',
                    checkpointId: 'cp-1',
                    officerId: 'off-1',
                    qrTokenVersionScanned: 1,
                    photoPath: 'site-1/chk-1.jpg',
                    photoSha256: 'abc123',
                    capturedAtClient: DateTime.utc(2026, 4, 21, 18),
                    syncedAtServer: DateTime.utc(2026, 4, 21, 18, 1),
                    latitude: -7.28,
                    longitude: 112.79,
                    accuracyMeters: 42,
                    distanceMeters: 28,
                    isMocked: false,
                    isOfflineSubmission: false,
                    officerNote: '',
                    autoStatus: AutoVerificationStatus.flaggedReview,
                    flagReasons: const [CheckinFlagReason.lowGpsAccuracy],
                    effectiveStatus: EffectiveCheckinStatus.flaggedReview,
                    createdAt: DateTime.utc(2026, 4, 21, 18, 1),
                    checkpointName: 'Gerbang Utama',
                    officerName: 'Petugas Jaga A',
                  ),
                ],
              ),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Buka Tabel Audit Lengkap'), findsOneWidget);
        expect(find.text('Petugas Jaga A'), findsOneWidget);
        expect(find.byType(V3RoundBarChart), findsOneWidget);

        // Verify Buka Tabel Audit Lengkap pushes real /admin/audit route (no fake 'Kembali ke Beranda' bar).
        await tester.tap(find.text('Buka Tabel Audit Lengkap'));
        await tester.pumpAndSettle();
        expect(find.byType(AdminAuditListScreen), findsOneWidget);
        expect(find.text('Kembali ke Beranda'), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(V3RoundBarChart), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey<String>('dock-tab-profil')));
        await tester.pumpAndSettle();

        expect(find.byType(UnifiedProfileTab), findsOneWidget);
        expect(find.text('MELATI01'), findsOneWidget);

        final manageButton = find.text('Kelola Anggota & Pengaturan Wilayah');
        await tester.ensureVisible(manageButton);
        await tester.tap(manageButton);
        await tester.pumpAndSettle();

        expect(find.byType(SiteMembersSettingsScreen), findsOneWidget);
        expect(find.text('Anggota & Pengaturan Wilayah'), findsOneWidget);
        expect(find.text('Rina Wijaya'), findsOneWidget);

        final openSettingsButton = find.text('Ubah Pengaturan Operasional');
        await tester.ensureVisible(openSettingsButton);
        await tester.tap(openSettingsButton);
        await tester.pumpAndSettle();
        expect(find.byType(SiteOperationalSettingsSheet), findsOneWidget);

        final saveButton = find.text('Simpan Pengaturan Wilayah');
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();
        expect(repo.updateSettingsCalls, 1);

        // Dismiss the floating save snackbar before tapping Setujui below it.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        final approveButton = find.text('Setujui');
        await tester.ensureVisible(approveButton);
        await tester.tap(approveButton);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(repo.approveMemberCalls, 1);
        expect(repo.lastApprovedRole, SiteRole.resident);
      },
    );

    testWidgets('opens SOS deep-link route for active officer and returns cleanly', (
      tester,
    ) async {
      await setViewport(tester, width: 360, height: 780);
      final repo = FakeAuthSiteRepository(
        initialUser: const AuthSessionUser(
          id: 'user-officer',
          email: 'petugas@ronda.id',
        ),
        initialSites: [
          _membershipWithSite(role: SiteRole.officer, userId: 'user-officer'),
        ],
      );
      addTearDown(repo.dispose);

      final container = ProviderContainer(
        overrides: [
          authSiteRepositoryProvider.overrideWithValue(repo),
          mapNetworkTilesEnabledProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RondaApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go(AppRoutes.sosDetail('sos-99'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Pelacak Darurat SOS'), findsOneWidget);

      await tester.tap(find.text('Kembali ke Beranda'));
      await tester.pumpAndSettle();
      expect(find.byType(V3FloatingPillDock), findsOneWidget);
    });

    testWidgets(
      'FCM token lifecycle: Guest -> User A login -> onTokenRefresh -> pre-signOut cleanup -> User B re-claim & deleteMyAccount cleanup',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final repo = FakeAuthSiteRepository(
          initialUser: null,
          userIdByEmail: const <String, String>{
            'usera@ronda.id': 'user-a',
            'userb@ronda.id': 'user-b',
          },
        );
        addTearDown(repo.dispose);

        final refreshController = StreamController<String>.broadcast();
        addTearDown(refreshController.close);

        const initialToken = 'fcm_reg_token_device_v1_real_token';
        const refreshedToken = 'fcm_reg_token_device_v2_refreshed';
        final sosRepo = _AuthAwareFcmSosRepository(repo);
        final pushService = PushNotificationService(
          fcmTokenFetcher: () async => initialToken,
          fcmTokenRefreshStream: refreshController.stream,
        );
        addTearDown(pushService.dispose);

        final container = ProviderContainer(
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(repo),
            sosRepositoryProvider.overrideWithValue(sosRepo),
            pushNotificationServiceProvider.overrideWithValue(pushService),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Starts unauthenticated on /login with zero registered tokens.
        expect(find.text('Masuk'), findsOneWidget);
        expect(sosRepo.registered, isEmpty);

        // (a) User A logs in -> RoleShell initializes and registers real FCM token for user-a.
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'usera@ronda.id',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'secret123',
        );
        await tester.tap(find.text('Masuk'));
        await tester.pumpAndSettle();

        expect(find.byType(V3FloatingPillDock), findsOneWidget);
        expect(sosRepo.registered.length, 1);
        expect(sosRepo.registered.last.userId, 'user-a');
        expect(sosRepo.registered.last.token, initialToken);

        // (c) Token refresh updates registerDeviceFcmToken for User A.
        refreshController.add(refreshedToken);
        await tester.pumpAndSettle();
        expect(sosRepo.registered.length, 2);
        expect(sosRepo.registered.last.userId, 'user-a');
        expect(sosRepo.registered.last.token, refreshedToken);

        // (b) User A signs out -> removeDeviceFcmToken runs BEFORE authSiteRepository.signOut().
        await container.read(authActionControllerProvider.notifier).signOut();
        await tester.pumpAndSettle();

        expect(sosRepo.removed.length, 1);
        expect(sosRepo.removed.single.userIdAtCall, 'user-a');
        expect(sosRepo.removed.single.token, refreshedToken);
        expect(pushService.cachedDeviceFcmToken, refreshedToken);
        expect(find.text('Masuk'), findsOneWidget);

        // User B logs in immediately in the same app run -> cached FCM token is re-claimed for user-b.
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'userb@ronda.id',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'secret456',
        );
        await tester.tap(find.text('Masuk'));
        await tester.pumpAndSettle();

        expect(find.byType(V3FloatingPillDock), findsOneWidget);
        expect(sosRepo.registered.length, 3);
        expect(sosRepo.registered.last.userId, 'user-b');
        expect(sosRepo.registered.last.token, refreshedToken);

        // deleteMyAccount also removes the token while auth.uid() is still active.
        final deleted = await container
            .read(authActionControllerProvider.notifier)
            .deleteMyAccount();
        await tester.pumpAndSettle();
        expect(deleted, isTrue);
        expect(sosRepo.removed.length, 2);
        expect(sosRepo.removed.last.userIdAtCall, 'user-b');
        expect(sosRepo.removed.last.token, refreshedToken);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CreateSiteScreen auto-initializes map center from user GPS and preserves manual map tap',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);

        // 1. Auto-initializes center from user GPS when no manual tap occurred.
        final autoRepo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'user-gps-1',
            email: 'admin@ronda.id',
          ),
        );
        addTearDown(autoRepo.dispose);

        final autoAdapter = _CreateSiteLocationAdapter(
          positionFuture: Future<Position>.value(
            Position(
              latitude: -6.90248,
              longitude: 107.61881,
              timestamp: DateTime.utc(2026, 4, 21, 15, 0),
              accuracy: 7.0,
              altitude: 0,
              altitudeAccuracy: 0,
              heading: 0,
              headingAccuracy: 0,
              speed: 0,
              speedAccuracy: 0,
              isMocked: false,
            ),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(autoRepo),
              locationServiceProvider.overrideWithValue(
                LocationService(adapter: autoAdapter),
              ),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Buat Wilayah Baru'));
        await tester.pumpAndSettle();
        expect(find.byType(CreateSiteScreen), findsOneWidget);
        expect(
          find.textContaining('Titik pusat: -6.90248, 107.61881'),
          findsOneWidget,
        );
        final autoMap = tester.widget<FlutterMap>(find.byType(FlutterMap));
        expect(autoMap.mapController!.camera.center.latitude, closeTo(-6.90248, 1e-4));
        expect(autoMap.mapController!.camera.center.longitude, closeTo(107.61881, 1e-4));

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama Wilayah'),
          'Perumahan Bandung Utara',
        );
        await tester.ensureVisible(find.text('Simpan & Buat Wilayah'));
        await tester.tap(find.text('Simpan & Buat Wilayah'));
        await tester.pumpAndSettle();

        final createdSites = await autoRepo.listMySites();
        expect(createdSites.single.site.centerLat, closeTo(-6.90248, 1e-5));
        expect(createdSites.single.site.centerLng, closeTo(107.61881, 1e-5));

        // 2. Manual map tap before delayed GPS resolves must NOT be overwritten.
        final manualRepo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'user-gps-2',
            email: 'admin2@ronda.id',
          ),
        );
        addTearDown(manualRepo.dispose);

        final delayedGps = Completer<Position>();
        final manualAdapter = _CreateSiteLocationAdapter(
          positionFuture: delayedGps.future,
        );

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(manualRepo),
              locationServiceProvider.overrideWithValue(
                LocationService(adapter: manualAdapter),
              ),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Buat Wilayah Baru'));
        await tester.pumpAndSettle();
        expect(find.byType(CreateSiteScreen), findsOneWidget);

        // User manually taps a point on the map before delayed GPS finishes.
        final manualMap = tester.widget<FlutterMap>(find.byType(FlutterMap));
        manualMap.options.onTap?.call(
          const TapPosition(Offset.zero, Offset.zero),
          const LatLng(-6.17539, 106.82715),
        );
        await tester.pump();

        delayedGps.complete(
          Position(
            latitude: -6.90248,
            longitude: 107.61881,
            timestamp: DateTime.utc(2026, 4, 21, 15, 0),
            accuracy: 6.5,
            altitude: 0,
            altitudeAccuracy: 0,
            heading: 0,
            headingAccuracy: 0,
            speed: 0,
            speedAccuracy: 0,
            isMocked: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Titik pusat: -6.17539, 106.82715'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Phase 15 Pilar 1 & 2: Default Site UX, Quick Switcher, Real Routes, Profil & PopScope', () {
    SiteMembershipWithSite makeSite({
      required String id,
      required String name,
      required SiteRole role,
      String userId = 'u-multi',
    }) {
      return SiteMembershipWithSite(
        membership: SiteMembership(
          id: 'mem-$id',
          siteId: id,
          userId: userId,
          role: role,
          status: MembershipStatus.active,
          unitAddress: 'Blok A1',
          joinedAt: DateTime.utc(2026, 4, 1),
        ),
        site: Site(
          id: id,
          name: name,
          siteType: SiteType.perumahan,
          addressSummary: 'Jl. $name',
          inviteCode: 'INV${id.toUpperCase()}',
          requireJoinApproval: true,
          centerLat: -6.2,
          centerLng: 106.8,
          defaultGeofenceMeters: 30,
          sosEscalationMinutes: 3,
          createdBy: 'admin-1',
          createdAt: DateTime.utc(2026, 4, 1),
        ),
      );
    }

    testWidgets(
      'Multi-site cold start lands on overhauled SiteOnboardingScreen, saves default site, and auto-enters on next launch',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final dao = UserSitePreferencesDao.inMemory();
        final site1 = makeSite(
          id: 'site-1',
          name: 'Perumahan Melati',
          role: SiteRole.resident,
        );
        final site2 = makeSite(
          id: 'site-2',
          name: 'Perumahan Cendana',
          role: SiteRole.admin,
        );

        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'u-multi',
            email: 'multi@ronda.id',
          ),
          initialProfile: UserProfile(
            id: 'u-multi',
            fullName: 'Pak Hendra',
            phoneWhatsapp: '081234560000',
            createdAt: DateTime.utc(2026, 4, 1),
          ),
          initialSites: [site1, site2],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              userSitePreferencesDaoProvider.overrideWithValue(dao),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SiteOnboardingScreen), findsOneWidget);
        expect(find.text('Wilayah Anda'), findsOneWidget);
        expect(find.text('Tambah atau Gabung Wilayah'), findsOneWidget);
        // Wilayah Anda appears ABOVE Tambah atau Gabung Wilayah.
        expect(
          tester.getTopLeft(find.text('Wilayah Anda')).dy,
          lessThan(tester.getTopLeft(find.text('Tambah atau Gabung Wilayah')).dy),
        );
        // No AppBar logout icon; Keluar dari Akun sits at the bottom.
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.logout_rounded),
          ),
          findsNothing,
        );
        expect(find.text('Keluar dari Akun'), findsOneWidget);
        // Default-checked checkbox for >= 2 active sites without default.
        expect(find.text('Jadikan sebagai wilayah utama saya'), findsOneWidget);
        final checkbox = tester.widget<CheckboxListTile>(
          find.byType(CheckboxListTile),
        );
        expect(checkbox.value, isTrue);

        // Tap Perumahan Cendana -> saves default + enters Admin home.
        await tester.tap(find.text('Perumahan Cendana'));
        await tester.pumpAndSettle();

        expect(find.byType(V3FloatingPillDock), findsOneWidget);
        expect(find.text('Perumahan Cendana'), findsOneWidget);
        expect((await dao.getPreferences('u-multi'))?.defaultSiteId, 'site-2');

        // Cold restart with same SQLite DAO auto-enters Perumahan Cendana directly.
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              userSitePreferencesDaoProvider.overrideWithValue(dao),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SiteOnboardingScreen), findsNothing);
        expect(find.byType(V3FloatingPillDock), findsOneWidget);
        expect(find.text('Perumahan Cendana'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RoleShell Quick Switcher, pushed /onboarding back navigation, PopScope tab back, and UnifiedProfileTab real routes work cleanly',
      (tester) async {
        await setViewport(tester, width: 390, height: 844);
        final dao = UserSitePreferencesDao.inMemory();
        await dao.saveDefaultSite(userId: 'u-multi', siteId: 'site-2');

        final site1 = makeSite(
          id: 'site-1',
          name: 'Perumahan Melati',
          role: SiteRole.officer,
        );
        final site2 = makeSite(
          id: 'site-2',
          name: 'Perumahan Cendana',
          role: SiteRole.admin,
        );
        final repo = FakeAuthSiteRepository(
          initialUser: const AuthSessionUser(
            id: 'u-multi',
            email: 'admin@ronda.id',
          ),
          initialProfile: UserProfile(
            id: 'u-multi',
            fullName: 'Pak Hendra',
            phoneWhatsapp: '081234560000',
            defaultSiteId: 'site-2',
            createdAt: DateTime.utc(2026, 4, 1),
          ),
          initialSites: [site1, site2],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authSiteRepositoryProvider.overrideWithValue(repo),
              userSitePreferencesDaoProvider.overrideWithValue(dao),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
            ],
            child: const RondaApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tappable AppBar header opens SiteQuickSwitcherSheet.
        expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('role-shell-site-switcher')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SiteQuickSwitcherSheet), findsOneWidget);
        expect(find.text('Pilih & Atur Wilayah'), findsOneWidget);

        // Star site-1 as new default inside Quick Switcher.
        await tester.tap(
          find.byKey(const ValueKey<String>('quick-switcher-star-site-1')),
        );
        await tester.pumpAndSettle();
        expect((await dao.getPreferences('u-multi'))?.defaultSiteId, 'site-1');

        // Push /onboarding via Kelola Semua Wilayah and pop back safely without redirect loop.
        await tester.ensureVisible(find.text('Kelola Semua Wilayah'));
        await tester.tap(find.text('Kelola Semua Wilayah'));
        await tester.pumpAndSettle();
        expect(find.byType(SiteOnboardingScreen), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(V3FloatingPillDock), findsOneWidget);

        // 2. PopScope returns from Peta tab (index 1) to Beranda (index 0) on system Back.
        await tester.tap(find.byKey(const ValueKey<String>('dock-tab-peta')));
        await tester.pumpAndSettle();
        expect(find.text('Peta'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Beranda'), findsOneWidget);

        // 3. Open UnifiedProfileTab for Admin: edit profile + push real GoRouter routes.
        await tester.tap(find.byKey(const ValueKey<String>('dock-tab-profil')));
        await tester.pumpAndSettle();
        expect(find.byType(UnifiedProfileTab), findsOneWidget);
        expect(find.text('Profil Pribadi'), findsOneWidget);
        expect(find.text('Wilayah Aktif & Wilayah Utama'), findsOneWidget);
        expect(find.text('Pintasan Layanan & Pengawasan'), findsOneWidget);
        expect(find.text('Diagnostik Notifikasi Darurat'), findsOneWidget);

        // Admin can edit and save personal profile.
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama Lengkap'),
          'Hendra Wijaya',
        );
        await tester.ensureVisible(find.text('Simpan Profil'));
        await tester.tap(find.text('Simpan Profil'));
        await tester.pumpAndSettle();
        expect((await repo.fetchMyProfile())?.fullName, 'Hendra Wijaya');

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Push /reports?tab=sos and pop back.
        final sosShortcut = find.text('Riwayat Darurat SOS');
        await tester.ensureVisible(sosShortcut);
        await tester.tap(sosShortcut);
        await tester.pumpAndSettle();
        expect(find.byType(ReportsHubScreen), findsOneWidget);
        expect(find.text('Laporan & Titip Rumah'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Push /admin/audit and pop back.
        final auditShortcut = find.text('Audit Patroli Pos');
        await tester.ensureVisible(auditShortcut);
        await tester.tap(auditShortcut);
        await tester.pumpAndSettle();
        expect(find.byType(AdminAuditListScreen), findsOneWidget);
        expect(find.text('Audit Patroli Pos'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Push /admin/compliance and pop back.
        final complianceShortcut = find.text('Rekap & Ekspor Kepatuhan');
        await tester.ensureVisible(complianceShortcut);
        await tester.tap(complianceShortcut);
        await tester.pumpAndSettle();
        expect(find.byType(ComplianceDashboardScreen), findsOneWidget);
        expect(find.text('Kepatuhan & Ekspor'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // 4. Switch to Officer site via Quick Switcher and confirm UnifiedProfileTab hides Admin-only controls.
        await tester.tap(
          find.byKey(const ValueKey<String>('role-shell-site-switcher')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Perumahan Melati'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey<String>('dock-tab-profil')));
        await tester.pumpAndSettle();
        expect(find.byType(UnifiedProfileTab), findsOneWidget);
        expect(find.text('Laporan Lingkungan & Titip Rumah'), findsOneWidget);
        expect(find.text('Riwayat Darurat SOS'), findsOneWidget);
        expect(find.text('Kelola Anggota & Pengaturan Wilayah'), findsNothing);
        expect(find.text('Audit Patroli Pos'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _CreateSiteLocationAdapter implements LocationAdapter {
  _CreateSiteLocationAdapter({required this.positionFuture});

  final Future<Position> positionFuture;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) =>
      positionFuture;

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      const Stream<Position>.empty();
}

class _AuthAwareFcmSosRepository extends UnconfiguredSosRepository {
  _AuthAwareFcmSosRepository(this._authRepo);

  final FakeAuthSiteRepository _authRepo;
  final List<({String userId, String token, DevicePlatform platform})>
  registered = <({String userId, String token, DevicePlatform platform})>[];
  final List<({String? userIdAtCall, String token})> removed =
      <({String? userIdAtCall, String token})>[];

  @override
  Future<void> registerDeviceFcmToken({
    required String fcmToken,
    required DevicePlatform platform,
  }) async {
    final user = _authRepo.currentUser;
    if (user == null) {
      throw const AuthFailure(
        message: 'Silakan masuk terlebih dahulu.',
        code: 'AUTH_REQUIRED',
      );
    }
    registered.add((userId: user.id, token: fcmToken, platform: platform));
  }

  @override
  Future<void> removeDeviceFcmToken(String fcmToken) async {
    removed.add((userIdAtCall: _authRepo.currentUser?.id, token: fcmToken));
  }
}

class _TestShiftCheckinsRepo extends UnconfiguredCheckinRepository {
  const _TestShiftCheckinsRepo(this._checkins);
  final List<PatrolCheckin> _checkins;

  @override
  Stream<List<PatrolCheckin>> watchShiftCheckins({
    required String siteId,
    DateTime? since,
    String? officerId,
  }) => Stream.value(_checkins);
}
