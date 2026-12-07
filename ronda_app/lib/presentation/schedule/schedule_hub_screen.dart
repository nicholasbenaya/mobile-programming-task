import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/schedule/handover_book_view.dart';
import 'package:ronda_app/presentation/schedule/schedule_calendar_view.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

enum ScheduleHubSection { calendar, handover }

/// Tracks the active [ScheduleHubScreen] sub-section so Home shortcuts can open Buku Mutasi directly.
class ScheduleHubSectionNotifier extends Notifier<ScheduleHubSection> {
  @override
  ScheduleHubSection build() => ScheduleHubSection.calendar;

  void select(ScheduleHubSection section) => state = section;
}

final scheduleHubSectionProvider =
    NotifierProvider<ScheduleHubSectionNotifier, ScheduleHubSection>(
      ScheduleHubSectionNotifier.new,
    );

/// Role-scoped V3 Schedule & Buku Mutasi Regu hub mounted inside `RoleShell` or standalone.
class ScheduleHubScreen extends ConsumerStatefulWidget {
  const ScheduleHubScreen({
    super.key,
    required this.activeMembership,
    this.initialDate,
    this.initialSection,
    this.showAppBar = false,
    this.handoverPhotoPicker,
    this.nowProvider,
  });

  final SiteMembershipWithSite activeMembership;
  final DateTime? initialDate;
  final ScheduleHubSection? initialSection;
  final bool showAppBar;
  final HandoverPhotoPicker? handoverPhotoPicker;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<ScheduleHubScreen> createState() => _ScheduleHubScreenState();
}

class _ScheduleHubScreenState extends ConsumerState<ScheduleHubScreen> {
  ScheduleHubSection? _localSection;

  @override
  void initState() {
    super.initState();
    _localSection = widget.initialSection;
  }

  @override
  void didUpdateWidget(covariant ScheduleHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection &&
        widget.initialSection != null) {
      _localSection = widget.initialSection;
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.activeMembership.membership.role;
    final site = widget.activeMembership.site;
    final userId = widget.activeMembership.membership.userId;

    if (role == SiteRole.resident) {
      final calendar = ScheduleCalendarView(
        siteId: site.id,
        site: site,
        role: role,
        currentUserId: userId,
        initialDate: widget.initialDate,
        nowProvider: widget.nowProvider,
      );
      if (!widget.showAppBar) return calendar;
      return Scaffold(
        appBar: AppBar(title: const Text('Jadwal Ronda')),
        body: SafeArea(child: calendar),
      );
    }

    final section = widget.initialSection != null
        ? (_localSection ?? widget.initialSection!)
        : ref.watch(scheduleHubSectionProvider);
    final tokens = context.civicTokens;
    final handovers = ref.watch(siteHandoversProvider(site.id)).asData?.value;
    final unreadCount = handovers == null
        ? 0
        : handovers.where((h) => !h.isAcknowledged).length;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            CivicTokens.spaceLg,
            CivicTokens.spaceSm,
            CivicTokens.spaceLg,
            CivicTokens.spaceXs,
          ),
          child: Material(
            color: tokens.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(CivicTokens.radiusBento),
              side: BorderSide(color: tokens.borderHairline),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceXs),
              child: SegmentedButton<ScheduleHubSection>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        CivicTokens.radiusControl,
                      ),
                    ),
                  ),
                ),
                segments: [
                  const ButtonSegment<ScheduleHubSection>(
                    value: ScheduleHubSection.calendar,
                    icon: Icon(Icons.calendar_month_outlined, size: 18),
                    label: Text('Jadwal Regu'),
                  ),
                  ButtonSegment<ScheduleHubSection>(
                    value: ScheduleHubSection.handover,
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    label: Text(
                      unreadCount > 0 ? 'Buku Mutasi ($unreadCount)' : 'Buku Mutasi',
                    ),
                  ),
                ],
                selected: <ScheduleHubSection>{section},
                onSelectionChanged: (selection) {
                  final next = selection.first;
                  if (widget.initialSection != null) {
                    setState(() => _localSection = next);
                  } else {
                    ref.read(scheduleHubSectionProvider.notifier).select(next);
                  }
                },
              ),
            ),
          ),
        ),
        Expanded(
          child: section == ScheduleHubSection.calendar
              ? ScheduleCalendarView(
                  siteId: site.id,
                  site: site,
                  role: role,
                  currentUserId: userId,
                  initialDate: widget.initialDate,
                  nowProvider: widget.nowProvider,
                )
              : HandoverBookView(
                  siteId: site.id,
                  currentUserId: userId,
                  photoPicker: widget.handoverPhotoPicker,
                  nowProvider: widget.nowProvider,
                ),
        ),
      ],
    );

    if (!widget.showAppBar) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Jadwal & Buku Mutasi')),
      body: SafeArea(child: content),
    );
  }
}
