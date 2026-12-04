import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/reports/empty_house_list_view.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/presentation/reports/incident_report_list_view.dart';
import 'package:ronda_app/providers/report_providers.dart';

enum _ReportsSection { incidents, emptyHouse }

/// Unified V3 Laporan Lingkungan (with anonymous mode) and Titip Rumah Kosong hub.
class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen({
    super.key,
    required this.activeMembership,
    this.reportPhotoPicker,
    this.onOpenOfficerEmptyHouseCheckin,
  });

  final SiteMembershipWithSite activeMembership;
  final ReportPhotoPicker? reportPhotoPicker;
  final Future<void> Function(EmptyHouseWatch watch)?
  onOpenOfficerEmptyHouseCheckin;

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

    // Show pending + active watch count ONLY for Staff; never expose site-wide count to Residents.
    final staffWatchCount = role.isStaff
        ? (ref
                  .watch(emptyHouseWatchesProvider(site.id))
                  .asData
                  ?.value
                  .where(
                    (w) =>
                        w.status == EmptyHouseStatus.pendingApproval ||
                        w.status == EmptyHouseStatus.active,
                  )
                  .length ??
              0)
        : 0;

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
              child: SegmentedButton<_ReportsSection>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment<_ReportsSection>(
                    value: _ReportsSection.incidents,
                    icon: Icon(Icons.assignment_outlined, size: 18),
                    label: Text('Laporan Lingkungan'),
                  ),
                  ButtonSegment<_ReportsSection>(
                    value: _ReportsSection.emptyHouse,
                    icon: const Icon(Icons.home_work_outlined, size: 18),
                    label: Text(
                      staffWatchCount > 0
                          ? 'Titip Rumah ($staffWatchCount)'
                          : 'Titip Rumah',
                    ),
                  ),
                ],
                selected: <_ReportsSection>{_section},
                onSelectionChanged: (selection) =>
                    setState(() => _section = selection.first),
              ),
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
              : EmptyHouseListView(
                  activeMembership: widget.activeMembership,
                  onOpenOfficerCheckin: widget.onOpenOfficerEmptyHouseCheckin,
                ),
        ),
      ],
    );
  }
}
