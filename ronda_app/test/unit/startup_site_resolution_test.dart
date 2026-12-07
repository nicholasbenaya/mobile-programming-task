import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/data/local/user_site_preferences_dao.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

SiteMembershipWithSite _membership({
  required String siteId,
  required String name,
  required SiteRole role,
  MembershipStatus status = MembershipStatus.active,
}) {
  return SiteMembershipWithSite(
    membership: SiteMembership(
      id: 'mem-$siteId',
      siteId: siteId,
      userId: 'user-1',
      role: role,
      status: status,
      unitAddress: 'Blok A1',
      joinedAt: DateTime.utc(2026, 4, 1),
    ),
    site: Site(
      id: siteId,
      name: name,
      siteType: SiteType.perumahan,
      addressSummary: 'Jl. Melati',
      inviteCode: 'CODE1234',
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

class _StubPrefsAuthRepo extends UnconfiguredAuthSiteRepository {
  _StubPrefsAuthRepo({
    required this.user,
    required this.profile,
    required this.sites,
  });

  final AuthSessionUser user;
  UserProfile? profile;
  final List<SiteMembershipWithSite> sites;
  final List<String?> setDefaultCalls = <String?>[];
  final StreamController<AuthSessionUser?> _authController =
      StreamController<AuthSessionUser?>.broadcast();

  void dispose() {
    _authController.close();
  }

  @override
  AuthSessionUser? get currentUser => user;

  @override
  Stream<AuthSessionUser?> watchAuthState() => _authController.stream;

  @override
  Future<UserProfile?> fetchMyProfile() async => profile;

  @override
  Future<List<SiteMembershipWithSite>> listMySites() async => sites;

  @override
  Future<UserProfile> setMyDefaultSite(String? siteId) async {
    setDefaultCalls.add(siteId);
    final base =
        profile ??
        UserProfile(
          id: user.id,
          fullName: 'Pengguna Uji',
          phoneWhatsapp: '081234567890',
          createdAt: DateTime.utc(2026, 4, 1),
        );
    profile = siteId == null
        ? base.copyWith(clearDefaultSite: true)
        : base.copyWith(defaultSiteId: siteId);
    return profile!;
  }
}

void main() {
  group('resolveStartupSite pure precedence rules', () {
    final siteA = _membership(
      siteId: 'site-a',
      name: 'Klaster A',
      role: SiteRole.resident,
    );
    final siteB = _membership(
      siteId: 'site-b',
      name: 'Klaster B',
      role: SiteRole.admin,
    );
    final siteOfficer = _membership(
      siteId: 'site-c',
      name: 'Klaster C',
      role: SiteRole.officer,
    );
    final pendingSite = _membership(
      siteId: 'site-pending',
      name: 'Klaster Pending',
      role: SiteRole.resident,
      status: MembershipStatus.pending,
    );
    final suspendedSite = _membership(
      siteId: 'site-suspended',
      name: 'Klaster Suspended',
      role: SiteRole.admin,
      status: MembershipStatus.suspended,
    );

    test('0 active sites (empty or pending-only) routes to Base Warga (/resident)', () {
      final empty = resolveStartupSite(
        memberships: const [],
        defaultSiteId: 'site-a',
        lastActiveSiteId: 'site-b',
      );
      expect(empty.target, StartupSiteTarget.baseWarga);
      expect(empty.selectedSiteId, isNull);
      expect(empty.activeMembership, isNull);
      expect(empty.destinationRoute, AppRoutes.residentHome);

      final pendingOnly = resolveStartupSite(
        memberships: [pendingSite, suspendedSite],
        defaultSiteId: 'site-pending',
        lastActiveSiteId: 'site-suspended',
      );
      expect(pendingOnly.target, StartupSiteTarget.baseWarga);
      expect(pendingOnly.selectedSiteId, isNull);
      expect(pendingOnly.destinationRoute, AppRoutes.residentHome);
    });

    test('1 active site auto-selects it and enters its role home even with extra pending sites', () {
      final oneOfficer = resolveStartupSite(
        memberships: [pendingSite, siteOfficer],
        defaultSiteId: null,
        lastActiveSiteId: null,
      );
      expect(oneOfficer.target, StartupSiteTarget.enterSite);
      expect(oneOfficer.selectedSiteId, 'site-c');
      expect(oneOfficer.activeMembership?.site.id, 'site-c');
      expect(oneOfficer.destinationRoute, AppRoutes.officerHome);
    });

    test('>= 2 active sites prefers active defaultSiteId over lastActiveSiteId', () {
      final resolved = resolveStartupSite(
        memberships: [siteA, siteB],
        defaultSiteId: 'site-b',
        lastActiveSiteId: 'site-a',
      );
      expect(resolved.target, StartupSiteTarget.enterSite);
      expect(resolved.selectedSiteId, 'site-b');
      expect(resolved.destinationRoute, AppRoutes.adminHome);
    });

    test('>= 2 active sites falls back to lastActiveSiteId when defaultSiteId is null or inactive', () {
      final fallbackNull = resolveStartupSite(
        memberships: [siteA, siteB],
        defaultSiteId: null,
        lastActiveSiteId: 'site-b',
      );
      expect(fallbackNull.target, StartupSiteTarget.enterSite);
      expect(fallbackNull.selectedSiteId, 'site-b');
      expect(fallbackNull.destinationRoute, AppRoutes.adminHome);

      final fallbackInactive = resolveStartupSite(
        memberships: [siteA, siteB, suspendedSite],
        defaultSiteId: 'site-suspended',
        lastActiveSiteId: 'site-a',
      );
      expect(fallbackInactive.target, StartupSiteTarget.enterSite);
      expect(fallbackInactive.selectedSiteId, 'site-a');
      expect(fallbackInactive.destinationRoute, AppRoutes.residentHome);
    });

    test('>= 2 active sites with neither valid default nor lastActive routes to /onboarding', () {
      final chooseSite = resolveStartupSite(
        memberships: [siteA, siteB],
        defaultSiteId: 'missing-site',
        lastActiveSiteId: null,
      );
      expect(chooseSite.target, StartupSiteTarget.chooseSiteOnboarding);
      expect(chooseSite.selectedSiteId, isNull);
      expect(chooseSite.activeMembership, isNull);
      expect(chooseSite.destinationRoute, AppRoutes.onboarding);
    });
  });

  group('UserSitePreferencesController dual-layer SQLite & Supabase sync', () {
    test(
      'loads cached SQLite preferences on startup, syncs remote defaultSiteId, and persists selectActiveSite / setDefaultSite',
      () async {
        final dao = UserSitePreferencesDao.inMemory();
        await dao.saveLastActiveSite(userId: 'user-1', siteId: 'site-a');

        final siteA = _membership(
          siteId: 'site-a',
          name: 'Klaster A',
          role: SiteRole.resident,
        );
        final siteB = _membership(
          siteId: 'site-b',
          name: 'Klaster B',
          role: SiteRole.admin,
        );

        final repo = _StubPrefsAuthRepo(
          user: const AuthSessionUser(id: 'user-1', email: 'u1@ronda.id'),
          profile: UserProfile(
            id: 'user-1',
            fullName: 'Budi Santoso',
            phoneWhatsapp: '081200001111',
            defaultSiteId: 'site-b',
            createdAt: DateTime.utc(2026, 4, 1),
          ),
          sites: [siteA, siteB],
        );
        addTearDown(repo.dispose);

        final container = ProviderContainer(
          overrides: [
            authSiteRepositoryProvider.overrideWithValue(repo),
            userSitePreferencesDaoProvider.overrideWithValue(dao),
          ],
        );
        addTearDown(container.dispose);

        final authSub = container.listen(authSessionProvider, (_, _) {});
        final prefsSub = container.listen(
          userSitePreferencesProvider,
          (_, _) {},
        );
        addTearDown(() {
          authSub.close();
          prefsSub.close();
        });

        await container.read(authSessionProvider.future);
        await container.read(mySitesProvider.future);
        await container.read(myProfileProvider.future);
        final prefs = await container.read(userSitePreferencesProvider.future);

        // Remote profile defaultSiteId synced into SQLite while preserving lastActiveSiteId.
        expect(prefs?.defaultSiteId, 'site-b');
        expect(prefs?.lastActiveSiteId, 'site-a');
        expect(container.read(activeMembershipProvider)?.site.id, 'site-b');

        // Explicit selectActiveSite updates selectedSiteIdProvider and persists lastActiveSiteId.
        await container
            .read(userSitePreferencesProvider.notifier)
            .selectActiveSite('site-a');
        expect(container.read(selectedSiteIdProvider), 'site-a');
        expect(container.read(activeMembershipProvider)?.site.id, 'site-a');
        expect((await dao.getPreferences('user-1'))?.lastActiveSiteId, 'site-a');

        // setDefaultSite optimistically updates SQLite immediately and calls repo.setMyDefaultSite.
        await container
            .read(userSitePreferencesProvider.notifier)
            .setDefaultSite('site-a');
        expect((await dao.getPreferences('user-1'))?.defaultSiteId, 'site-a');
        expect(repo.setDefaultCalls, ['site-a']);
        expect(container.read(effectiveDefaultSiteIdProvider), 'site-a');

        // Clearing default site persists null both locally and remotely.
        await container
            .read(userSitePreferencesProvider.notifier)
            .setDefaultSite(null);
        expect((await dao.getPreferences('user-1'))?.defaultSiteId, isNull);
        expect(repo.setDefaultCalls, ['site-a', null]);
      },
    );
  });
}
