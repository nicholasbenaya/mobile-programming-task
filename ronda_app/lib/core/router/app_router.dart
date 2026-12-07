import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/admin/site_members_settings_screen.dart';
import 'package:ronda_app/presentation/auth/create_site_screen.dart';
import 'package:ronda_app/presentation/auth/login_screen.dart';
import 'package:ronda_app/presentation/auth/pending_approval_screen.dart';
import 'package:ronda_app/presentation/auth/register_screen.dart';
import 'package:ronda_app/presentation/auth/site_onboarding_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_detail_screen.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/sos/sos_detail_tracker_screen.dart';
import 'package:ronda_app/providers/audit_providers.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';

abstract final class AppRoutes {
  static const String root = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String onboarding = '/onboarding';
  static const String createSite = '/onboarding/create-site';
  static const String pendingApproval = '/pending-approval';
  static const String adminHome = '/admin';
  static const String officerHome = '/officer';
  static const String residentHome = '/resident';
  static const String reports = '/reports';
  static const String adminAudit = '/admin/audit';
  static const String adminAuditDetailLegacy = '/admin/audit-detail';
  static const String adminAuditDetailPattern = '/admin/audit/:checkinId';
  static const String adminCompliance = '/admin/compliance';
  static const String adminSiteManagement = '/admin/site-management';
  static const String sosDetailPattern = '/sos/:sosId';

  static String sosDetail(String sosId) => '/sos/$sosId';

  static String reportsWithTab(String tab) => '$reports?tab=$tab';

  static String adminAuditDetail(String checkinId) => '$adminAudit/$checkinId';

  static String homeForRole(SiteRole role) => switch (role) {
    SiteRole.admin => adminHome,
    SiteRole.officer => officerHome,
    SiteRole.resident => residentHome,
  };
}

/// Bridges Riverpod auth, membership, and cached preference updates into GoRouter.
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this._ref) {
    _ref.listen(authSessionProvider, (_, _) => notifyListeners());
    _ref.listen(mySitesProvider, (_, _) => notifyListeners());
    _ref.listen(selectedSiteIdProvider, (_, _) => notifyListeners());
    _ref.listen(userSitePreferencesProvider, (_, _) => notifyListeners());
    _ref.listen(myProfileProvider, (_, _) => notifyListeners());
  }

  final Ref _ref;
}

bool _isAdminOnlyRoute(String location) =>
    location == AppRoutes.adminAudit ||
    location == AppRoutes.adminAuditDetailLegacy ||
    location.startsWith('${AppRoutes.adminAudit}/') ||
    location == AppRoutes.adminCompliance ||
    location == AppRoutes.adminSiteManagement;

/// Pure redirect resolver enforcing auth, startup site resolution, and RBAC guards.
String? resolveAppRedirect({
  required String location,
  required bool isAuthLoading,
  required bool isAuthenticated,
  required bool isSitesLoading,
  required SiteMembershipWithSite? activeMembership,
  required bool hasPendingMembership,
  StartupSiteTarget? startupTarget,
}) {
  if (isAuthLoading) {
    return location == AppRoutes.root ? null : AppRoutes.root;
  }

  final isAuthRoute =
      location == AppRoutes.login || location == AppRoutes.register;
  if (!isAuthenticated) {
    return isAuthRoute ? null : AppRoutes.login;
  }

  if (isSitesLoading) {
    if (location == AppRoutes.root) {
      return null;
    }
    return isAuthRoute ? AppRoutes.root : null;
  }

  final destinationForUser =
      startupTarget == StartupSiteTarget.chooseSiteOnboarding &&
              activeMembership == null
          ? AppRoutes.onboarding
          : (activeMembership != null
              ? AppRoutes.homeForRole(activeMembership.membership.role)
              : AppRoutes.residentHome);

  if (location == AppRoutes.root || isAuthRoute) {
    return destinationForUser;
  }

  // Always allow authenticated users to switch, create, or join sites explicitly.
  if (location == AppRoutes.onboarding || location == AppRoutes.createSite) {
    return null;
  }

  // Pending status is shown as a live banner inside Base Warga, never a blocking wall.
  if (location == AppRoutes.pendingApproval) {
    return destinationForUser;
  }

  if (location.startsWith('/sos/') || location == AppRoutes.reports) {
    return activeMembership != null ? null : destinationForUser;
  }

  if (_isAdminOnlyRoute(location)) {
    final isAdmin = activeMembership?.membership.role == SiteRole.admin;
    return isAdmin ? null : destinationForUser;
  }

  final isRoleRoute =
      location == AppRoutes.adminHome ||
      location == AppRoutes.officerHome ||
      location == AppRoutes.residentHome;
  if (isRoleRoute) {
    if (activeMembership == null) {
      if (startupTarget == StartupSiteTarget.chooseSiteOnboarding) {
        return AppRoutes.onboarding;
      }
      return location == AppRoutes.residentHome ? null : AppRoutes.residentHome;
    }
    final expectedHome = AppRoutes.homeForRole(activeMembership.membership.role);
    if (location != expectedHome) {
      return expectedHome;
    }
    return null;
  }

  return destinationForUser;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.root,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authSessionProvider);
      final sitesState = ref.read(mySitesProvider);
      final prefsState = ref.read(userSitePreferencesProvider);
      final sites = sitesState.asData?.value;
      final selectedSiteId = ref.read(selectedSiteIdProvider);
      final activeCount =
          sites?.where((item) => item.membership.isActive).length ?? 0;
      final waitingForPrefs =
          activeCount >= 2 &&
          selectedSiteId == null &&
          prefsState.isLoading &&
          !prefsState.hasValue;
      final defaultSiteId = ref.read(effectiveDefaultSiteIdProvider);
      final lastActiveSiteId = prefsState.asData?.value?.lastActiveSiteId;
      final startupResolution = sites == null
          ? null
          : resolveStartupSite(
              memberships: sites,
              defaultSiteId: defaultSiteId,
              lastActiveSiteId: lastActiveSiteId,
            );
      final activeMembership = resolveActiveMembership(
        sites,
        selectedSiteId,
        defaultSiteId: defaultSiteId,
        lastActiveSiteId: lastActiveSiteId,
      );
      final hasPending =
          sites?.any((item) => item.membership.isPending) ?? false;

      return resolveAppRedirect(
        location: state.matchedLocation,
        isAuthLoading: authState.isLoading && !authState.hasValue,
        isAuthenticated: authState.asData?.value != null,
        isSitesLoading: sitesState.isLoading || waitingForPrefs,
        activeMembership: activeMembership,
        hasPendingMembership: hasPending,
        startupTarget: startupResolution?.target,
      );
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.root,
        builder: (context, state) => const Scaffold(
          body: SafeArea(
            child: LoadingStateView(
              message: 'Memeriksa sesi dan wilayah aktif...',
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const SiteOnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.createSite,
        builder: (context, state) => const CreateSiteScreen(),
      ),
      GoRoute(
        path: AppRoutes.pendingApproval,
        builder: (context, state) => const PendingApprovalScreen(),
      ),
      GoRoute(
        path: AppRoutes.adminHome,
        builder: (context, state) => const RoleShell(role: SiteRole.admin),
      ),
      GoRoute(
        path: AppRoutes.officerHome,
        builder: (context, state) => const RoleShell(role: SiteRole.officer),
      ),
      GoRoute(
        path: AppRoutes.residentHome,
        builder: (context, state) => const RoleShell(role: SiteRole.resident),
      ),
      GoRoute(
        path: AppRoutes.reports,
        builder: (context, state) => _ActiveMembershipRouteWrapper(
          title: 'Laporan & Titip Rumah',
          builder: (active) {
            final extra = state.extra;
            final section = extra is ReportsSection
                ? extra
                : ReportsSection.fromQuery(
                    state.uri.queryParameters['tab'] ??
                        (extra is String ? extra : null),
                  );
            return ReportsHubScreen(
              activeMembership: active,
              initialSection: section,
              showAppBar: true,
            );
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.adminAudit,
        builder: (context, state) => _ActiveMembershipRouteWrapper(
          title: 'Audit Patroli Pos',
          builder: (active) {
            final presetParam = state.uri.queryParameters['preset'];
            final preset = presetParam == 'all'
                ? AuditFilterPreset.all
                : AuditFilterPreset.flaggedReview;
            return AdminAuditListScreen(
              siteId: active.site.id,
              initialPreset: preset,
              showAppBar: true,
            );
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.adminAuditDetailLegacy,
        builder: (context, state) => _ActiveMembershipRouteWrapper(
          title: 'Detail Audit Patroli',
          builder: (active) {
            final extra = state.extra;
            if (extra is PatrolCheckin) {
              return AdminAuditDetailScreen(
                siteId: active.site.id,
                checkin: extra,
              );
            }
            return _missingRouteFallback(context, 'Data pemeriksaan tidak ditemukan.');
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.adminAuditDetailPattern,
        builder: (context, state) => _ActiveMembershipRouteWrapper(
          title: 'Detail Audit Patroli',
          builder: (active) {
            final extra = state.extra;
            if (extra is PatrolCheckin) {
              return AdminAuditDetailScreen(
                siteId: active.site.id,
                checkin: extra,
              );
            }
            final checkinId = state.pathParameters['checkinId'] ?? '';
            return _AuditDetailByIdRouteView(
              siteId: active.site.id,
              checkinId: checkinId,
            );
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.adminCompliance,
        builder: (context, state) => _ActiveMembershipRouteWrapper(
          title: 'Kepatuhan & Ekspor',
          builder: (active) => ComplianceDashboardScreen(
            siteId: active.site.id,
            siteName: active.site.name,
            showAppBar: true,
            onOpenAuditQueue: () => context.push(AppRoutes.adminAudit),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.adminSiteManagement,
        builder: (context, state) => _ActiveMembershipRouteWrapper(
          title: 'Anggota & Pengaturan Wilayah',
          builder: (active) => SiteMembersSettingsScreen(
            activeMembership: active,
            showAppBar: true,
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.sosDetailPattern,
        builder: (context, state) {
          final sosId = state.pathParameters['sosId'] ?? '';
          return SosDetailTrackerScreen(sosId: sosId);
        },
      ),
    ],
    errorBuilder: (context, state) => _missingRouteFallback(
      context,
      'Halaman yang diminta tidak tersedia di aplikasi RondaDigital.',
    ),
  );

  ref.onDispose(router.dispose);
  return router;
});

Widget _missingRouteFallback(BuildContext context, String description) =>
    Scaffold(
      appBar: AppBar(title: const Text('Halaman Tidak Ditemukan')),
      body: EmptyStateView(
        title: 'Tautan tidak dikenali',
        description: description,
        icon: Icons.wrong_location_outlined,
        actionLabel: 'Kembali ke Beranda',
        onAction: () => context.go(AppRoutes.residentHome),
      ),
    );

class _ActiveMembershipRouteWrapper extends ConsumerWidget {
  const _ActiveMembershipRouteWrapper({
    required this.title,
    required this.builder,
  });

  final String title;
  final Widget Function(SiteMembershipWithSite active) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeMembershipProvider);
    if (active == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: EmptyStateView(
          title: 'Belum ada wilayah aktif',
          description: 'Pilih atau gabung wilayah terlebih dahulu untuk membuka halaman ini.',
          icon: Icons.location_city_outlined,
          actionLabel: 'Kembali ke Beranda',
          onAction: () => context.go(AppRoutes.residentHome),
        ),
      );
    }
    return builder(active);
  }
}

class _AuditDetailByIdRouteView extends ConsumerWidget {
  const _AuditDetailByIdRouteView({
    required this.siteId,
    required this.checkinId,
  });

  final String siteId;
  final String checkinId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final params = AuditQueryParams(siteId: siteId, preset: AuditFilterPreset.all);
    final queueAsync = ref.watch(auditQueueProvider(params));
    return queueAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Detail Audit Patroli')),
        body: const LoadingStateView(message: 'Memuat data pemeriksaan...'),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Detail Audit Patroli')),
        body: ErrorStateView.fromFailure(
          AppFailure.fromException(error),
          onRetry: () => ref.invalidate(auditQueueProvider(params)),
        ),
      ),
      data: (items) {
        for (final item in items) {
          if (item.id == checkinId) {
            return AdminAuditDetailScreen(siteId: siteId, checkin: item);
          }
        }
        return _missingRouteFallback(context, 'Data pemeriksaan #$checkinId tidak ditemukan.');
      },
    );
  }
}
