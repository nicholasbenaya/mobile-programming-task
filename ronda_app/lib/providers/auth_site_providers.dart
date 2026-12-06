import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_database.dart';
import 'package:ronda_app/data/local/user_site_preferences_dao.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/supabase_auth_site_repository.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/profile.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/auth_site_repository.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Fallback repository used until Supabase runtime wiring is injected in ProviderScope.
class UnconfiguredAuthSiteRepository implements AuthSiteRepository {
  const UnconfiguredAuthSiteRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message:
            'Koneksi layanan backend belum aktif. Atur SUPABASE_URL dan SUPABASE_ANON_KEY terlebih dahulu.',
        code: 'BACKEND_NOT_WIRED',
      );

  @override
  AuthSessionUser? get currentUser => null;

  @override
  Stream<AuthSessionUser?> watchAuthState() => const Stream.empty();

  @override
  Future<AuthSessionUser> signIn({
    required String email,
    required String password,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<AuthSessionUser> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phoneWhatsapp,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> signOut() async {}

  @override
  Future<void> sendPasswordResetEmail({required String email}) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<void> deleteMyAccount() => Future.error(_notConfiguredFailure);

  @override
  Future<List<NearbySiteSummary>> findNearbyActiveSites({
    required double latitude,
    required double longitude,
    double radiusMeters = 1000,
  }) async => const <NearbySiteSummary>[];

  @override
  Future<UserProfile?> fetchMyProfile() async => null;

  @override
  Future<UserProfile> updateMyProfile({
    required String fullName,
    required String phoneWhatsapp,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<UserProfile> setMyDefaultSite(String? siteId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<List<SiteMembershipWithSite>> listMySites() async =>
      const <SiteMembershipWithSite>[];

  @override
  Future<Site> createSite({
    required String name,
    required SiteType siteType,
    String addressSummary = '',
    required double centerLat,
    required double centerLng,
    int defaultGeofenceMeters = 30,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<SiteMembership> joinSiteByCode({
    required String inviteCode,
    String unitAddress = '',
  }) => Future.error(_notConfiguredFailure);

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
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<Site> regenerateInviteCode(String siteId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<SiteMembership> updateMyUnitAddress({
    required String siteId,
    required String unitAddress,
  }) => Future.error(_notConfiguredFailure);

  @override
  Stream<List<SiteMemberDetail>> watchSiteMembers(String siteId) =>
      Stream.value(const <SiteMemberDetail>[]);

  @override
  Future<SiteMembership> updateMember({
    required String membershipId,
    SiteRole? role,
    MembershipStatus? status,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> removeMember(String membershipId) =>
      Future.error(_notConfiguredFailure);
}

final authSiteRepositoryProvider = Provider<AuthSiteRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredAuthSiteRepository();
  }
  try {
    return SupabaseAuthSiteRepository(ref.watch(supabaseClientProvider));
  } on ConfigurationFailure {
    return const UnconfiguredAuthSiteRepository();
  }
});

/// Shared local SQLite database for offline queues and per-user site preferences.
final offlineDatabaseProvider = Provider<OfflineDatabase>((ref) {
  final db = OfflineDatabase();
  ref.onDispose(() {
    unawaited(db.close());
  });
  return db;
});

/// SQLite-backed per-user default and last-active site preferences DAO.
final userSitePreferencesDaoProvider = Provider<UserSitePreferencesDao>((ref) {
  return UserSitePreferencesDao(ref.watch(offlineDatabaseProvider));
});

/// Controls whether FlutterMap fetches live OSM tiles (disabled automatically in `flutter test`).
final mapNetworkTilesEnabledProvider = Provider<bool>(
  (ref) => !Platform.environment.containsKey('FLUTTER_TEST'),
);

final authSessionProvider = StreamProvider<AuthSessionUser?>((ref) async* {
  final repository = ref.watch(authSiteRepositoryProvider);
  yield repository.currentUser;
  yield* repository.watchAuthState();
});

final myProfileProvider = FutureProvider<UserProfile?>((ref) async {
  final user = ref.watch(authSessionProvider).asData?.value;
  if (user == null) {
    return null;
  }
  return ref.watch(authSiteRepositoryProvider).fetchMyProfile();
});

class SelectedSiteIdController extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(authSessionProvider);
    return null;
  }

  void selectSite(String? siteId) {
    state = siteId;
  }
}

final selectedSiteIdProvider =
    NotifierProvider<SelectedSiteIdController, String?>(
      SelectedSiteIdController.new,
    );

class MySitesNotifier extends AsyncNotifier<List<SiteMembershipWithSite>> {
  @override
  Future<List<SiteMembershipWithSite>> build() async {
    final user = await ref.watch(authSessionProvider.future);
    if (user == null) {
      return const <SiteMembershipWithSite>[];
    }
    return ref.watch(authSiteRepositoryProvider).listMySites();
  }

  Future<void> refresh() async {
    final user = ref.read(authSessionProvider).asData?.value;
    if (user == null) {
      state = const AsyncData(<SiteMembershipWithSite>[]);
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authSiteRepositoryProvider).listMySites(),
    );
  }

  Future<Site> createSite({
    required String name,
    required SiteType siteType,
    String addressSummary = '',
    required double centerLat,
    required double centerLng,
    int defaultGeofenceMeters = 30,
  }) async {
    final site = await ref.read(authSiteRepositoryProvider).createSite(
      name: name,
      siteType: siteType,
      addressSummary: addressSummary,
      centerLat: centerLat,
      centerLng: centerLng,
      defaultGeofenceMeters: defaultGeofenceMeters,
    );
    await refresh();
    await ref
        .read(userSitePreferencesProvider.notifier)
        .selectActiveSite(site.id);
    return site;
  }

  Future<SiteMembership> joinSiteByCode({
    required String inviteCode,
    String unitAddress = '',
  }) async {
    final membership = await ref.read(authSiteRepositoryProvider).joinSiteByCode(
      inviteCode: inviteCode.trim().toUpperCase(),
      unitAddress: unitAddress.trim(),
    );
    await refresh();
    if (membership.isActive) {
      await ref
          .read(userSitePreferencesProvider.notifier)
          .selectActiveSite(membership.siteId);
    }
    return membership;
  }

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
    final updated = await ref
        .read(authSiteRepositoryProvider)
        .updateSiteSettings(
          siteId: siteId,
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
    await refresh();
    return updated;
  }

  Future<Site> regenerateInviteCode(String siteId) async {
    final updated = await ref
        .read(authSiteRepositoryProvider)
        .regenerateInviteCode(siteId);
    await refresh();
    return updated;
  }

  Future<SiteMembership> updateMyUnitAddress({
    required String siteId,
    required String unitAddress,
  }) async {
    final updated = await ref
        .read(authSiteRepositoryProvider)
        .updateMyUnitAddress(siteId: siteId, unitAddress: unitAddress.trim());
    await refresh();
    return updated;
  }
}

final mySitesProvider =
    AsyncNotifierProvider<MySitesNotifier, List<SiteMembershipWithSite>>(
      MySitesNotifier.new,
    );

enum StartupSiteTarget {
  /// 0 active sites -> land directly in Base Warga (`/resident`).
  baseWarga,

  /// 1 active site, or >= 2 active sites resolved via `defaultSiteId` / `lastActiveSiteId`.
  enterSite,

  /// >= 2 active sites without an active `defaultSiteId` or `lastActiveSiteId`.
  chooseSiteOnboarding,
}

/// Deterministic startup site resolution output used by providers and `GoRouter`.
class StartupSiteResolution {
  const StartupSiteResolution({
    required this.target,
    required this.selectedSiteId,
    required this.activeMembership,
    required this.destinationRoute,
  });

  final StartupSiteTarget target;
  final String? selectedSiteId;
  final SiteMembershipWithSite? activeMembership;
  final String destinationRoute;
}

String _homeRouteForRole(SiteRole role) => switch (role) {
  SiteRole.admin => '/admin',
  SiteRole.officer => '/officer',
  SiteRole.resident => '/resident',
};

/// Pure startup site resolver implementing Phase 15 Pilar 1 precedence rules.
StartupSiteResolution resolveStartupSite({
  required List<SiteMembershipWithSite> memberships,
  required String? defaultSiteId,
  required String? lastActiveSiteId,
}) {
  final activeSites = memberships
      .where((item) => item.membership.isActive)
      .toList(growable: false);

  if (activeSites.isEmpty) {
    return const StartupSiteResolution(
      target: StartupSiteTarget.baseWarga,
      selectedSiteId: null,
      activeMembership: null,
      destinationRoute: '/resident',
    );
  }

  if (activeSites.length == 1) {
    final only = activeSites.first;
    return StartupSiteResolution(
      target: StartupSiteTarget.enterSite,
      selectedSiteId: only.site.id,
      activeMembership: only,
      destinationRoute: _homeRouteForRole(only.membership.role),
    );
  }

  final normalizedDefault = defaultSiteId?.trim();
  if (normalizedDefault != null && normalizedDefault.isNotEmpty) {
    for (final item in activeSites) {
      if (item.site.id == normalizedDefault) {
        return StartupSiteResolution(
          target: StartupSiteTarget.enterSite,
          selectedSiteId: item.site.id,
          activeMembership: item,
          destinationRoute: _homeRouteForRole(item.membership.role),
        );
      }
    }
  }

  final normalizedLastActive = lastActiveSiteId?.trim();
  if (normalizedLastActive != null && normalizedLastActive.isNotEmpty) {
    for (final item in activeSites) {
      if (item.site.id == normalizedLastActive) {
        return StartupSiteResolution(
          target: StartupSiteTarget.enterSite,
          selectedSiteId: item.site.id,
          activeMembership: item,
          destinationRoute: _homeRouteForRole(item.membership.role),
        );
      }
    }
  }

  return const StartupSiteResolution(
    target: StartupSiteTarget.chooseSiteOnboarding,
    selectedSiteId: null,
    activeMembership: null,
    destinationRoute: '/onboarding',
  );
}

/// Manages 0 ms SQLite-cached site preferences synced with remote `profiles.default_site_id`.
class UserSitePreferencesController
    extends AsyncNotifier<UserSitePreferences?> {
  bool _hasOptimisticDefault = false;
  String? _optimisticDefaultSiteId;

  @override
  Future<UserSitePreferences?> build() async {
    _hasOptimisticDefault = false;
    _optimisticDefaultSiteId = null;

    final user = ref.watch(authSessionProvider).asData?.value;
    if (user == null) {
      return null;
    }

    final dao = ref.watch(userSitePreferencesDaoProvider);
    ref.listen<AsyncValue<UserProfile?>>(myProfileProvider, (_, next) {
      if (next.isLoading || next.hasError || !next.hasValue) return;
      final profile = next.value;
      if (profile != null && profile.id == user.id) {
        unawaited(_syncRemoteDefault(user.id, profile.defaultSiteId));
      }
    });

    final cached = await dao.getPreferences(user.id);
    final profileAsync = ref.read(myProfileProvider);
    final loadedProfile =
        !profileAsync.isLoading && !profileAsync.hasError && profileAsync.hasValue
            ? profileAsync.value
            : null;
    if (loadedProfile != null &&
        loadedProfile.id == user.id &&
        !_hasOptimisticDefault &&
        loadedProfile.defaultSiteId != cached?.defaultSiteId) {
      return dao.syncRemoteDefaultSite(
        userId: user.id,
        remoteDefaultSiteId: loadedProfile.defaultSiteId,
      );
    }
    return cached;
  }

  Future<void> _syncRemoteDefault(
    String userId,
    String? remoteDefaultSiteId,
  ) async {
    if (_hasOptimisticDefault) {
      if (remoteDefaultSiteId == _optimisticDefaultSiteId) {
        _hasOptimisticDefault = false;
      } else {
        return;
      }
    }
    final current = state.asData?.value;
    if (current != null &&
        current.userId == userId &&
        current.defaultSiteId == remoteDefaultSiteId) {
      return;
    }
    final dao = ref.read(userSitePreferencesDaoProvider);
    final synced = await dao.syncRemoteDefaultSite(
      userId: userId,
      remoteDefaultSiteId: remoteDefaultSiteId,
    );
    if (!ref.mounted) return;
    if (ref.read(authSessionProvider).asData?.value?.id == userId) {
      state = AsyncData<UserSitePreferences?>(synced);
    }
  }

  /// Selects an active site immediately and persists `last_active_site_id` in SQLite.
  Future<void> selectActiveSite(String? siteId) async {
    final normalized = siteId?.trim();
    final effective =
        normalized != null && normalized.isNotEmpty ? normalized : null;
    ref.read(selectedSiteIdProvider.notifier).selectSite(effective);

    final userId = ref.read(authSessionProvider).asData?.value?.id;
    if (userId == null) return;
    final dao = ref.read(userSitePreferencesDaoProvider);
    final updated = await dao.saveLastActiveSite(
      userId: userId,
      siteId: effective,
    );
    if (!ref.mounted) return;
    if (ref.read(authSessionProvider).asData?.value?.id == userId) {
      state = AsyncData<UserSitePreferences?>(updated);
    }
  }

  /// Optimistically updates SQLite `default_site_id` and syncs Supabase in the background.
  Future<void> setDefaultSite(String? siteId) async {
    final normalized = siteId?.trim();
    final effective =
        normalized != null && normalized.isNotEmpty ? normalized : null;
    final userId = ref.read(authSessionProvider).asData?.value?.id;
    if (userId == null) return;

    // Keep the user on their current live site when pinning a different startup default.
    if (ref.read(selectedSiteIdProvider) == null) {
      final sites = ref.read(mySitesProvider).asData?.value;
      final currentPrefs = state.asData?.value;
      final currentDefault =
          currentPrefs?.defaultSiteId ??
          ref.read(myProfileProvider).asData?.value?.defaultSiteId;
      final currentActiveId = resolveActiveMembership(
        sites,
        null,
        defaultSiteId: currentDefault,
        lastActiveSiteId: currentPrefs?.lastActiveSiteId,
      )?.site.id;
      if (currentActiveId != null) {
        ref.read(selectedSiteIdProvider.notifier).selectSite(currentActiveId);
      }
    }

    _hasOptimisticDefault = true;
    _optimisticDefaultSiteId = effective;

    final dao = ref.read(userSitePreferencesDaoProvider);
    final optimistic = await dao.saveDefaultSite(
      userId: userId,
      siteId: effective,
    );
    if (!ref.mounted) return;
    if (ref.read(authSessionProvider).asData?.value?.id == userId) {
      state = AsyncData<UserSitePreferences?>(optimistic);
    }

    try {
      await ref.read(authSiteRepositoryProvider).setMyDefaultSite(effective);
      if (!ref.mounted) return;
      ref.invalidate(myProfileProvider);
    } catch (_) {
      // Preserve local SQLite preference when offline or backend is unconfigured.
      _hasOptimisticDefault = false;
    }
  }
}

final userSitePreferencesProvider =
    AsyncNotifierProvider<UserSitePreferencesController, UserSitePreferences?>(
      UserSitePreferencesController.new,
    );

/// Effective default site ID preferring local SQLite cache and falling back to remote profile.
final effectiveDefaultSiteIdProvider = Provider<String?>((ref) {
  final prefsState = ref.watch(userSitePreferencesProvider);
  if (prefsState.hasValue && prefsState.asData?.value != null) {
    return prefsState.asData!.value!.defaultSiteId;
  }
  return ref.watch(myProfileProvider).asData?.value?.defaultSiteId;
});

/// Startup site resolution computed from loaded memberships and cached site preferences.
final startupSiteResolutionProvider = Provider<StartupSiteResolution?>((ref) {
  final sites = ref.watch(mySitesProvider).asData?.value;
  if (sites == null) return null;
  final prefs = ref.watch(userSitePreferencesProvider).asData?.value;
  final defaultSiteId = ref.watch(effectiveDefaultSiteIdProvider);
  return resolveStartupSite(
    memberships: sites,
    defaultSiteId: defaultSiteId,
    lastActiveSiteId: prefs?.lastActiveSiteId,
  );
});

/// Pure resolver selecting the active membership (preferring explicit [selectedSiteId]).
SiteMembershipWithSite? resolveActiveMembership(
  List<SiteMembershipWithSite>? sites,
  String? selectedSiteId, {
  String? defaultSiteId,
  String? lastActiveSiteId,
}) {
  if (sites == null || sites.isEmpty) {
    return null;
  }

  final activeSites = sites.where((item) => item.membership.isActive).toList();
  if (activeSites.isEmpty) {
    return null;
  }

  if (selectedSiteId != null) {
    for (final item in activeSites) {
      if (item.site.id == selectedSiteId) {
        return item;
      }
    }
  }

  return resolveStartupSite(
    memberships: sites,
    defaultSiteId: defaultSiteId,
    lastActiveSiteId: lastActiveSiteId,
  ).activeMembership;
}

/// Resolves the currently active site membership, preferring the user's explicit selection.
final activeMembershipProvider = Provider<SiteMembershipWithSite?>((ref) {
  final sites = ref.watch(mySitesProvider).asData?.value;
  final selectedId = ref.watch(selectedSiteIdProvider);
  final prefs = ref.watch(userSitePreferencesProvider).asData?.value;
  final defaultSiteId = ref.watch(effectiveDefaultSiteIdProvider);
  return resolveActiveMembership(
    sites,
    selectedId,
    defaultSiteId: defaultSiteId,
    lastActiveSiteId: prefs?.lastActiveSiteId,
  );
});

final pendingMembershipsProvider = Provider<List<SiteMembershipWithSite>>((
  ref,
) {
  final sites = ref.watch(mySitesProvider).asData?.value;
  if (sites == null) {
    return const <SiteMembershipWithSite>[];
  }
  return sites.where((item) => item.membership.isPending).toList();
});

final siteMembersProvider = StreamProvider.family<List<SiteMemberDetail>, String>(
  (ref, siteId) {
    return ref.watch(authSiteRepositoryProvider).watchSiteMembers(siteId);
  },
);

typedef NearbySiteQuery = ({
  double latitude,
  double longitude,
  double radiusMeters,
});

/// Queries safe public neighborhood summaries within 1 km for unregistered Base Warga view.
final nearbyActiveSitesProvider =
    FutureProvider.family<List<NearbySiteSummary>, NearbySiteQuery>((
      ref,
      query,
    ) {
      return ref
          .watch(authSiteRepositoryProvider)
          .findNearbyActiveSites(
            latitude: query.latitude,
            longitude: query.longitude,
            radiusMeters: query.radiusMeters,
          );
    });

class AuthActionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authSiteRepositoryProvider)
          .signIn(email: email.trim(), password: password);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phoneWhatsapp,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authSiteRepositoryProvider)
          .signUp(
            email: email.trim(),
            password: password,
            fullName: fullName.trim(),
            phoneWhatsapp: phoneWhatsapp.trim(),
          );
    });
    state = result;
    return !result.hasError;
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(pushNotificationServiceProvider)
          .unregisterCurrentToken(ref.read(sosRepositoryProvider));
      await ref.read(authSiteRepositoryProvider).signOut();
      ref.read(selectedSiteIdProvider.notifier).selectSite(null);
    });
  }

  Future<bool> sendPasswordResetEmail({required String email}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authSiteRepositoryProvider)
          .sendPasswordResetEmail(email: email.trim());
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> deleteMyAccount() async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(pushNotificationServiceProvider)
          .unregisterCurrentToken(ref.read(sosRepositoryProvider));
      await ref.read(authSiteRepositoryProvider).deleteMyAccount();
      ref.read(selectedSiteIdProvider.notifier).selectSite(null);
      ref.invalidate(mySitesProvider);
      ref.invalidate(myProfileProvider);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> updateMyProfile({
    required String fullName,
    required String phoneWhatsapp,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authSiteRepositoryProvider)
          .updateMyProfile(
            fullName: fullName.trim(),
            phoneWhatsapp: phoneWhatsapp.trim(),
          );
      ref.invalidate(myProfileProvider);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> updateMember({
    required String membershipId,
    SiteRole? role,
    MembershipStatus? status,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authSiteRepositoryProvider)
          .updateMember(membershipId: membershipId, role: role, status: status);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> removeMember(String membershipId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(authSiteRepositoryProvider).removeMember(membershipId);
    });
    state = result;
    return !result.hasError;
  }
}

final authActionControllerProvider =
    NotifierProvider<AuthActionController, AsyncValue<void>>(
      AuthActionController.new,
    );

/// Human-readable Indonesian labels for site types and roles across auth/admin UI.
extension SiteTypeLabels on SiteType {
  String get labelId => switch (this) {
    SiteType.desa => 'Desa / Kelurahan',
    SiteType.perumahan => 'Perumahan',
    SiteType.rtRw => 'RT / RW',
    SiteType.klaster => 'Klaster',
    SiteType.fasilitas => 'Fasilitas',
    SiteType.lainnya => 'Lainnya',
  };
}

extension SiteRoleLabels on SiteRole {
  String get labelId => switch (this) {
    SiteRole.admin => 'Admin Wilayah',
    SiteRole.officer => 'Petugas Patroli',
    SiteRole.resident => 'Warga',
  };
}
