import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/reports/empty_house_list_view.dart';
import 'package:ronda_app/presentation/reports/incident_report_form_sheet.dart';
import 'package:ronda_app/presentation/reports/incident_report_list_view.dart';
import 'package:ronda_app/presentation/sos/sos_history_list_view.dart';
import 'package:ronda_app/providers/report_providers.dart';

/// Top-level sections inside [ReportsHubScreen], addressable via `/reports?tab=...`.
enum ReportsSection {
  incidents,
  sosHistory,
  emptyHouse;

  static ReportsSection fromQuery(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    return switch (normalized) {
      'sos' || 'sos-history' => ReportsSection.sosHistory,
      'empty-house' || 'titip-rumah' => ReportsSection.emptyHouse,
      _ => ReportsSection.incidents,
    };
  }
}

/// Unified Laporan Lingkungan, Riwayat SOS, and Titip Rumah Kosong hub.
class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen({
    super.key,
    required this.activeMembership,
    this.initialSection = ReportsSection.incidents,
    this.showAppBar = false,
    this.reportPhotoPicker,
    this.onOpenOfficerEmptyHouseCheckin,
  });

  final SiteMembershipWithSite activeMembership;
  final ReportsSection initialSection;
  final bool showAppBar;
  final ReportPhotoPicker? reportPhotoPicker;
  final Future<void> Function(EmptyHouseWatch watch)?
  onOpenOfficerEmptyHouseCheckin;

  @override
  ConsumerState<ReportsHubScreen> createState() => _ReportsHubScreenState();
}

class _ReportsHubScreenState extends ConsumerState<ReportsHubScreen> {
  late ReportsSection _section;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
  }

  @override
  void didUpdateWidget(covariant ReportsHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      _section = widget.initialSection;
    }
  }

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
              child: SegmentedButton<ReportsSection>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        CivicTokens.radiusControl,
                      ),
                    ),
                  ),
                  textStyle: WidgetStatePropertyAll(
                    Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                segments: [
                  const ButtonSegment<ReportsSection>(
                    value: ReportsSection.incidents,
                    label: Text(
                      'Laporan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const ButtonSegment<ReportsSection>(
                    value: ReportsSection.sosHistory,
                    label: Text(
                      'Riwayat SOS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment<ReportsSection>(
                    value: ReportsSection.emptyHouse,
                    label: Text(
                      staffWatchCount > 0
                          ? 'Titip Rumah ($staffWatchCount)'
                          : 'Titip Rumah',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: <ReportsSection>{_section},
                onSelectionChanged: (selection) =>
                    setState(() => _section = selection.first),
              ),
            ),
          ),
        ),
        Expanded(
          child: switch (_section) {
            ReportsSection.incidents => IncidentReportListView(
              site: site,
              role: role,
              photoPicker: widget.reportPhotoPicker,
            ),
            ReportsSection.sosHistory => SosHistoryListView(siteId: site.id),
            ReportsSection.emptyHouse => EmptyHouseListView(
              activeMembership: widget.activeMembership,
              onOpenOfficerCheckin: widget.onOpenOfficerEmptyHouseCheckin,
            ),
          },
        ),
      ],
    );

    if (!widget.showAppBar) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan & Titip Rumah')),
      body: SafeArea(child: content),
    );
  }
}
