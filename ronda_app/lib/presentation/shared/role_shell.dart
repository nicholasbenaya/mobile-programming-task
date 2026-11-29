import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/core/router/app_router.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/admin/site_members_settings_screen.dart';
import 'package:ronda_app/presentation/auth/member_profile_panel.dart';
import 'package:ronda_app/presentation/checkin/admin_audit_list_screen.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/presentation/reports/reports_hub_screen.dart';
import 'package:ronda_app/presentation/schedule/schedule_hub_screen.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/sos/active_sos_banner.dart';
import 'package:ronda_app/presentation/sos/officer_sos_profile_tab.dart';
import 'package:ronda_app/presentation/sos/resident_home_sos_screen.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/sos_providers.dart';

class _ShellTabSpec {
  const _ShellTabSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.body,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget body;
}

/// Responsive 4-tab operational shell (NavigationBar < 600 dp, NavigationRail >= 600 dp).
class RoleShell extends ConsumerStatefulWidget {
  const RoleShell({super.key, required this.role});

  final SiteRole role;

  @override
  ConsumerState<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends ConsumerState<RoleShell> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .initialize(
              sosRepository: ref.read(sosRepositoryProvider),
              onOpenSosRoute: (route) {
                if (mounted) {
                  context.go(route);
                }
              },
            ),
      );
    });
  }

  @override
  void didUpdateWidget(covariant RoleShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.role != widget.role) {
      _selectedIndex = 0;
    }
  }

  List<_ShellTabSpec> _tabsForRole(SiteMembershipWithSite active) {
    return switch (widget.role) {
      SiteRole.admin => <_ShellTabSpec>[
        _ShellTabSpec(
          label: 'Monitor & Audit',
          icon: Icons.shield_outlined,
          selectedIcon: Icons.shield,
          body: _SegmentedSplitTab(
            firstLabel: 'Antrean Audit',
            firstIcon: Icons.fact_check_outlined,
            firstChild: AdminAuditListScreen(siteId: active.site.id),
            secondLabel: 'Peta Pos',
            secondIcon: Icons.map_outlined,
            secondChild: PatrolMapScreen(activeMembership: active),
            thirdLabel: 'Kepatuhan',
            thirdBuilder: (selectFirst) => ComplianceDashboardScreen(
              siteId: active.site.id,
              siteName: active.site.name,
              onOpenAuditQueue: selectFirst,
            ),
          ),
        ),
        _ShellTabSpec(
          label: 'Jadwal',
          icon: Icons.calendar_month_outlined,
          selectedIcon: Icons.calendar_month,
          body: ScheduleHubScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'Laporan',
          icon: Icons.assignment_outlined,
          selectedIcon: Icons.assignment,
          body: ReportsHubScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'Wilayah & Anggota',
          icon: Icons.groups_outlined,
          selectedIcon: Icons.groups,
          body: SiteMembersSettingsScreen(activeMembership: active),
        ),
      ],
      SiteRole.officer => <_ShellTabSpec>[
        _ShellTabSpec(
          label: 'Patroli',
          icon: Icons.map_outlined,
          selectedIcon: Icons.map,
          body: PatrolMapScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'Jadwal & Mutasi',
          icon: Icons.calendar_month_outlined,
          selectedIcon: Icons.calendar_month,
          body: ScheduleHubScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'Laporan',
          icon: Icons.assignment_outlined,
          selectedIcon: Icons.assignment,
          body: ReportsHubScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'SOS & Profil',
          icon: Icons.emergency_share_outlined,
          selectedIcon: Icons.emergency_share,
          body: OfficerSosProfileTab(activeMembership: active),
        ),
      ],
      SiteRole.resident => <_ShellTabSpec>[
        _ShellTabSpec(
          label: 'Beranda & SOS',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home,
          body: ResidentHomeSosScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'Peta & Jadwal',
          icon: Icons.map_outlined,
          selectedIcon: Icons.map,
          body: _SegmentedSplitTab(
            firstLabel: 'Peta Pos',
            firstIcon: Icons.map_outlined,
            firstChild: PatrolMapScreen(activeMembership: active),
            secondLabel: 'Jadwal Jaga',
            secondIcon: Icons.calendar_month_outlined,
            secondChild: ScheduleHubScreen(activeMembership: active),
          ),
        ),
        _ShellTabSpec(
          label: 'Lapor',
          icon: Icons.report_problem_outlined,
          selectedIcon: Icons.report_problem,
          body: ReportsHubScreen(activeMembership: active),
        ),
        _ShellTabSpec(
          label: 'Profil',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          body: MemberProfilePanel(active: active, allowUnitEdit: true),
        ),
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeMembershipProvider);
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    if (active == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('RondaDigital')),
        body: EmptyStateView(
          title: 'Belum ada wilayah aktif',
          description:
              'Pilih wilayah aktif Anda terlebih dahulu untuk melanjutkan.',
          icon: Icons.location_city_outlined,
          actionLabel: 'Pilih Wilayah',
          onAction: () => context.go(AppRoutes.onboarding),
        ),
      );
    }

    final tabs = _tabsForRole(active);
    final currentIndex = _selectedIndex.clamp(0, tabs.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 600;
        final currentBody = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ActiveSosBanner(siteId: active.site.id, role: widget.role),
            Expanded(child: tabs[currentIndex].body),
          ],
        );

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  active.site.name,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleLarge,
                ),
                Text(
                  widget.role.labelId,
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              if (useRail)
                TextButton.icon(
                  onPressed: () => context.go(AppRoutes.onboarding),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Ganti Wilayah'),
                )
              else
                IconButton(
                  tooltip: 'Ganti Wilayah',
                  onPressed: () => context.go(AppRoutes.onboarding),
                  icon: const Icon(Icons.swap_horiz_rounded),
                ),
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
                        backgroundColor: tokens.surfaceElevated,
                        indicatorColor: tokens.statusFlaggedTint,
                        destinations: tabs
                            .map(
                              (tab) => NavigationRailDestination(
                                icon: Icon(tab.icon),
                                selectedIcon: Icon(
                                  tab.selectedIcon,
                                  color: tokens.statusFlagged,
                                ),
                                label: Text(tab.label),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: tokens.borderHairline,
                      ),
                      Expanded(child: currentBody),
                    ],
                  )
                : currentBody,
          ),
          bottomNavigationBar: useRail
              ? null
              : NavigationBar(
                  selectedIndex: currentIndex,
                  onDestinationSelected: (index) =>
                      setState(() => _selectedIndex = index),
                  destinations: tabs
                      .map(
                        (tab) => NavigationDestination(
                          icon: Icon(tab.icon),
                          selectedIcon: Icon(tab.selectedIcon),
                          label: tab.label,
                        ),
                      )
                      .toList(growable: false),
                ),
        );
      },
    );
  }
}

enum _SplitView { first, second, third }

class _SegmentedSplitTab extends StatefulWidget {
  const _SegmentedSplitTab({
    required this.firstLabel,
    required this.firstIcon,
    required this.firstChild,
    required this.secondLabel,
    required this.secondIcon,
    required this.secondChild,
    this.thirdLabel,
    this.thirdBuilder,
  });

  final String firstLabel;
  final IconData firstIcon;
  final Widget firstChild;
  final String secondLabel;
  final IconData secondIcon;
  final Widget secondChild;
  final String? thirdLabel;
  final Widget Function(VoidCallback selectFirst)? thirdBuilder;

  @override
  State<_SegmentedSplitTab> createState() => _SegmentedSplitTabState();
}

class _SegmentedSplitTabState extends State<_SegmentedSplitTab> {
  _SplitView _view = _SplitView.first;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final hasThird = widget.thirdLabel != null && widget.thirdBuilder != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface,
            border: Border(bottom: BorderSide(color: tokens.borderHairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CivicTokens.spaceMd,
              vertical: CivicTokens.spaceSm,
            ),
            child: SegmentedButton<_SplitView>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<_SplitView>(
                  value: _SplitView.first,
                  icon: hasThird ? null : Icon(widget.firstIcon, size: 18),
                  label: Text(
                    widget.firstLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<_SplitView>(
                  value: _SplitView.second,
                  icon: hasThird ? null : Icon(widget.secondIcon, size: 18),
                  label: Text(
                    widget.secondLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasThird)
                  ButtonSegment<_SplitView>(
                    value: _SplitView.third,
                    label: Text(
                      widget.thirdLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              selected: <_SplitView>{_view},
              onSelectionChanged: (selection) =>
                  setState(() => _view = selection.first),
            ),
          ),
        ),
        Expanded(
          child: switch (_view) {
            _SplitView.first => widget.firstChild,
            _SplitView.second => widget.secondChild,
            _SplitView.third =>
              hasThird
                  ? widget.thirdBuilder!(
                      () => setState(() => _view = _SplitView.first),
                    )
                  : widget.firstChild,
          },
        ),
      ],
    );
  }
}
