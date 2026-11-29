import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/reports/empty_house_list_view.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/presentation/reports/incident_report_list_view.dart';
import 'package:ronda_app/providers/report_providers.dart';

enum _ReportsSection { incidents, emptyHouse }

/// Unified Non-SOS Incident Reporting & Lapor Rumah Kosong hub mounted inside `RoleShell`.
class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen({
    super.key,
    required this.activeMembership,
    this.reportPhotoPicker,
  });

  final SiteMembershipWithSite activeMembership;
  final ReportPhotoPicker? reportPhotoPicker;

  @override
  ConsumerState<ReportsHubScreen> createState() => _ReportsHubScreenState();
}

class _ReportsHubScreenState extends ConsumerState<ReportsHubScreen> {
  _ReportsSection _section = _ReportsSection.incidents;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final role = widget.activeMembership.membership.role;
    final site = widget.activeMembership.site;

    // Show active empty house count badge ONLY for Staff (never expose site-wide count to Residents).
    final staffActiveCount = role.isStaff
        ? (ref
                  .watch(emptyHouseWatchesProvider(site.id))
                  .asData
                  ?.value
                  .where((w) => w.status == EmptyHouseStatus.active)
                  .length ??
              0)
        : 0;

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
            child: SegmentedButton<_ReportsSection>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment<_ReportsSection>(
                  value: _ReportsSection.incidents,
                  icon: Icon(Icons.assignment_outlined, size: 18),
                  label: Text('Laporan'),
                ),
                ButtonSegment<_ReportsSection>(
                  value: _ReportsSection.emptyHouse,
                  icon: const Icon(Icons.home_work_outlined, size: 18),
                  label: Text(
                    staffActiveCount > 0
                        ? 'Rumah Kosong ($staffActiveCount)'
                        : 'Rumah Kosong',
                  ),
                ),
              ],
              selected: <_ReportsSection>{_section},
              onSelectionChanged: (selection) =>
                  setState(() => _section = selection.first),
            ),
          ),
        ),
        Expanded(
          child: _section == _ReportsSection.incidents
              ? IncidentReportListView(
                  site: site,
                  role: role,
                  photoPicker: widget.reportPhotoPicker,
                )
              : EmptyHouseListView(activeMembership: widget.activeMembership),
        ),
      ],
    );
  }
}
