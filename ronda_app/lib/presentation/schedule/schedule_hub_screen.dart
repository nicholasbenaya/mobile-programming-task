import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/schedule/handover_book_view.dart';
import 'package:ronda_app/presentation/schedule/schedule_calendar_view.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

enum _ScheduleHubSection { calendar, handover }

/// Role-scoped V3 Schedule & Buku Mutasi Regu hub mounted inside `RoleShell`.
class ScheduleHubScreen extends ConsumerStatefulWidget {
  const ScheduleHubScreen({
    super.key,
    required this.activeMembership,
    this.initialDate,
    this.handoverPhotoPicker,
    this.nowProvider,
  });

  final SiteMembershipWithSite activeMembership;
  final DateTime? initialDate;
  final HandoverPhotoPicker? handoverPhotoPicker;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<ScheduleHubScreen> createState() => _ScheduleHubScreenState();
}

class _ScheduleHubScreenState extends ConsumerState<ScheduleHubScreen> {
  _ScheduleHubSection _section = _ScheduleHubSection.calendar;

  @override
  Widget build(BuildContext context) {
    final role = widget.activeMembership.membership.role;
    final site = widget.activeMembership.site;
    final userId = widget.activeMembership.membership.userId;

    if (role == SiteRole.resident) {
      return ScheduleCalendarView(
        siteId: site.id,
        site: site,
        role: role,
        currentUserId: userId,
        initialDate: widget.initialDate,
        nowProvider: widget.nowProvider,
      );
    }

    final tokens = context.civicTokens;
    final handovers = ref.watch(siteHandoversProvider(site.id)).asData?.value;
    final unreadCount = handovers == null
        ? 0
        : handovers.where((h) => !h.isAcknowledged).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            CivicTokens.spaceLg,
            CivicTokens.spaceSm,
            CivicTokens.spaceLg,
            CivicTokens.spaceXs,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceXs),
              child: SegmentedButton<_ScheduleHubSection>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment<_ScheduleHubSection>(
                    value: _ScheduleHubSection.calendar,
                    icon: Icon(Icons.calendar_month_outlined, size: 18),
                    label: Text('Jadwal Regu'),
                  ),
                  ButtonSegment<_ScheduleHubSection>(
                    value: _ScheduleHubSection.handover,
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    label: Text(
                      unreadCount > 0 ? 'Buku Mutasi ($unreadCount)' : 'Buku Mutasi',
                    ),
                  ),
                ],
                selected: <_ScheduleHubSection>{_section},
                onSelectionChanged: (selection) =>
                    setState(() => _section = selection.first),
              ),
            ),
          ),
        ),
        Expanded(
          child: _section == _ScheduleHubSection.calendar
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
  }
}
