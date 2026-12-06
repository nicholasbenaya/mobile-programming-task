import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/auth/create_site_screen.dart';
import 'package:ronda_app/presentation/auth/join_site_sheet.dart';
import 'package:ronda_app/presentation/home/shared_timeline_home_screen.dart';
import 'package:ronda_app/presentation/home/unregistered_home_view.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/presentation/profile/unified_profile_tab.dart';
import 'package:ronda_app/presentation/schedule/schedule_hub_screen.dart';
import 'package:ronda_app/presentation/shared/site_quick_switcher_sheet.dart';
import 'package:ronda_app/presentation/shared/v3_floating_pill_dock.dart';
import 'package:ronda_app/presentation/sos/active_sos_banner.dart';
import 'package:ronda_app/presentation/sos/sos_realtime_notification_watcher.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Unified 4-tab operational shell (`Beranda | Peta | Jadwal | Profil`).
/// Renders [V3FloatingPillDock] on `< 840 dp` and [NavigationRail] on `>= 840 dp`.
/// Wraps content in [PopScope] so Back on non-Beranda tabs returns to `Beranda`.
class RoleShell extends ConsumerStatefulWidget {
  const RoleShell({super.key, this.role, this.nowProvider});

  final SiteRole? role;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends ConsumerState<RoleShell> {
  int _selectedIndex = 0;
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _handleAppResumed);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final pushService = ref.read(pushNotificationServiceProvider);
      final wasFcmInitialized = pushService.isFcmInitialized;
      await pushService.initialize(
        sosRepository: ref.read(sosRepositoryProvider),
        onOpenSosRoute: (route) {
          if (mounted) {
            GoRouter.maybeOf(context)?.go(route);
          }
        },
      );
      if (!mounted) return;
      if (wasFcmInitialized) {
        _syncTokenIfAuthenticated();
      }
    });
  }

  void _syncTokenIfAuthenticated() {
    if (!mounted || ref.read(authSessionProvider).asData?.value == null) return;
    unawaited(
      ref.read(pushNotificationServiceProvider).syncTokenForCurrentUser(
        ref.read(sosRepositoryProvider),
      ),
    );
  }

  void _handleAppResumed() {
    if (!mounted) return;
    _syncTokenIfAuthenticated();
    final active = ref.read(activeMembershipProvider);
    if (active == null) return;
    final siteId = active.site.id;
    ref.invalidate(activeSosEventsProvider(siteId));
    ref.invalidate(sosHistoryProvider(siteId));
    ref.invalidate(siteMonthSchedulesProvider);
    ref.invalidate(officerShiftGateProvider(siteId));
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant RoleShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.role != widget.role) {
      _selectedIndex = 0;
    }
  }

  void _openJoinSiteSheet() => showModalBottomSheet<void>(
    context: context, isScrollControlled: true, useSafeArea: true,
    builder: (_) => const JoinSiteSheet(),
  );

  void _openCreateSite() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(AppRoutes.createSite);
    } else {
      Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const CreateSiteScreen()));
    }
  }

  Widget _buildTabBody({
    required int index,
    required SiteMembershipWithSite? active,
  }) {
    if (active == null) {
      return switch (index) {
        0 => UnregisteredHomeView(
          onOpenJoinSheet: _openJoinSiteSheet,
          onOpenCreateSite: _openCreateSite,
        ),
        1 => UnregisteredNearbyMapPanel(
          onOpenJoinSheet: _openJoinSiteSheet,
          onOpenCreateSite: _openCreateSite,
        ),
        2 => _UnregisteredSchedulePromptView(
          onOpenJoinSheet: _openJoinSiteSheet,
          onOpenCreateSite: _openCreateSite,
        ),
        _ => const UnifiedProfileTab(activeMembership: null),
      };
    }

    return switch (index) {
      0 => SharedTimelineHomeScreen(
        activeMembership: active,
        onSelectShellTab: (tab) => setState(() => _selectedIndex = tab),
        nowProvider: widget.nowProvider,
      ),
      1 => PatrolMapScreen(activeMembership: active),
      2 => ScheduleHubScreen(activeMembership: active),
      _ => UnifiedProfileTab(activeMembership: active),
    };
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authSessionProvider, (prev, next) {
      final prevId = prev?.asData?.value?.id;
      final nextId = next.asData?.value?.id;
      if (nextId != null && nextId != prevId) {
        _syncTokenIfAuthenticated();
      }
    });
    final active = ref.watch(activeMembershipProvider);
    final effectiveRole =
        active?.membership.role ?? widget.role ?? SiteRole.resident;
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    const dockItems = V3DockItem.defaults;
    final currentIndex = _selectedIndex.clamp(0, dockItems.length - 1);

    return PopScope(
      canPop: currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedIndex != 0) {
          setState(() => _selectedIndex = 0);
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useRail = constraints.maxWidth >= 840;
          final tabBody = _buildTabBody(index: currentIndex, active: active);

          final mainContent = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (active != null) ...[
                SosRealtimeNotificationWatcher(activeMembership: active),
                ActiveSosBanner(siteId: active.site.id, role: effectiveRole),
              ],
              Expanded(child: tabBody),
            ],
          );

          return Scaffold(
            appBar: AppBar(
              title: InkWell(
                key: const ValueKey<String>('role-shell-site-switcher'),
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                onTap: () => showSiteQuickSwitcherSheet(context),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceXs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              active?.site.name ?? 'RondaDigital',
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleLarge,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: tokens.inkPrimary),
                        ],
                      ),
                      Text(
                        active != null ? effectiveRole.labelId : 'Warga (Belum Gabung Wilayah)',
                        style: textTheme.labelSmall?.copyWith(color: tokens.inkSecondary),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                if (active == null)
                  TextButton.icon(onPressed: _openJoinSiteSheet, icon: const Icon(Icons.vpn_key_outlined, size: 18), label: const Text('Gabung')),
                const SizedBox(width: CivicTokens.spaceXs),
              ],
            ),
            body: SafeArea(
              child: useRail
                  ? Row(
                      children: [
                        NavigationRail(
                          selectedIndex: currentIndex,
                          onDestinationSelected: (index) =>
                              setState(() => _selectedIndex = index),
                          labelType: NavigationRailLabelType.all,
                          backgroundColor: tokens.surface,
                          indicatorColor: tokens.dockActiveBackground,
                          selectedIconTheme: IconThemeData(
                            color: tokens.dockActiveForeground,
                          ),
                          unselectedIconTheme: IconThemeData(
                            color: tokens.inkSecondary,
                          ),
                          destinations: dockItems
                              .map(
                                (item) => NavigationRailDestination(
                                  icon: Icon(item.icon),
                                  selectedIcon: Icon(item.activeIcon),
                                  label: Text(item.label),
                                ),
                              )
                              .toList(growable: false),
                        ),
                        Expanded(child: mainContent),
                      ],
                    )
                  : mainContent,
            ),
            bottomNavigationBar: useRail
                ? null
                : V3FloatingPillDock(
                    selectedIndex: currentIndex,
                    onDestinationSelected: (index) =>
                        setState(() => _selectedIndex = index),
                  ),
          );
        },
      ),
    );
  }
}

class _UnregisteredSchedulePromptView extends StatelessWidget {
  const _UnregisteredSchedulePromptView({
    required this.onOpenJoinSheet,
    required this.onOpenCreateSite,
  });

  final VoidCallback onOpenJoinSheet;
  final VoidCallback onOpenCreateSite;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceXl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.calendar_month_outlined,
                    size: 36,
                    color: tokens.brandPrimary,
                  ),
                  const SizedBox(height: CivicTokens.spaceMd),
                  Text(
                    'Jadwal Regu Jaga Wilayah',
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge,
                  ),
                  const SizedBox(height: CivicTokens.spaceXs),
                  Text(
                    'Setelah tergabung ke wilayah, Anda dapat memantau jadwal regu jaga harian lingkungan Anda di sini.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: CivicTokens.spaceLg),
                  FilledButton(
                    onPressed: onOpenJoinSheet,
                    child: const Text('Gabung Wilayah'),
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  OutlinedButton(
                    onPressed: onOpenCreateSite,
                    child: const Text('Buat Wilayah Baru'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
