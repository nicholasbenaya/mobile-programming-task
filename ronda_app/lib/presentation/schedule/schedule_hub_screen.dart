import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/schedule/handover_book_view.dart';
import 'package:ronda_app/presentation/schedule/schedule_calendar_view.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

enum _ScheduleHubSection { calendar, handover }

/// Role-scoped Schedule & Buku Mutasi hub mounted inside `RoleShell`.
/// Admin & Officer switch between Jadwal & Tukar Shift and Buku Mutasi; Resident sees read-only roster.
class ScheduleHubScreen extends ConsumerStatefulWidget {
  const ScheduleHubScreen({
    super.key,
    required this.activeMembership,
    this.initialDate,
    this.handoverPhotoPicker,
  });

  final SiteMembershipWithSite activeMembership;
  final DateTime? initialDate;
  final HandoverPhotoPicker? handoverPhotoPicker;

  @override
  ConsumerState<ScheduleHubScreen> createState() => _ScheduleHubScreenState();
}

class _ScheduleHubScreenState extends ConsumerState<ScheduleHubScreen> {
  _ScheduleHubSection _section = _ScheduleHubSection.calendar;

  @override
  Widget build(BuildContext context) {
    final role = widget.activeMembership.membership.role;
    final siteId = widget.activeMembership.site.id;
    final userId = widget.activeMembership.membership.userId;

    if (role == SiteRole.resident) {
      return ScheduleCalendarView(
        siteId: siteId,
        role: role,
        currentUserId: userId,
        initialDate: widget.initialDate,
      );
    }

    final tokens = context.civicTokens;
    final handovers = ref.watch(siteHandoversProvider(siteId)).asData?.value;
    final unreadCount = handovers == null
        ? 0
        : handovers.where((h) => !h.isAcknowledged).length;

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
              horizontal: CivicTokens.spaceLg,
              vertical: CivicTokens.spaceSm,
            ),
            child: SegmentedButton<_ScheduleHubSection>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment<_ScheduleHubSection>(
                  value: _ScheduleHubSection.calendar,
                  icon: Icon(Icons.calendar_month_outlined, size: 18),
                  label: Text('Jadwal & Tukar'),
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
        Expanded(
          child: _section == _ScheduleHubSection.calendar
              ? ScheduleCalendarView(
                  siteId: siteId,
                  role: role,
                  currentUserId: userId,
                  initialDate: widget.initialDate,
                )
              : HandoverBookView(
                  siteId: siteId,
                  currentUserId: userId,
                  photoPicker: widget.handoverPhotoPicker,
                ),
        ),
      ],
    );
  }
}
