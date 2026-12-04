import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/compliance_repository.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/shared/role_shell.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/compliance_providers.dart';

class _FakeComplianceRepository implements ComplianceRepository {
  _FakeComplianceRepository({
    this.summaryByPeriod = const <String, MonthlyComplianceSummary>{},
    this.throwOnFetch = false,
  });

  final Map<String, MonthlyComplianceSummary> summaryByPeriod;
  final bool throwOnFetch;
  int csvExports = 0;
  int pdfExports = 0;
  int? lastExportYear;
  int? lastExportMonth;

  @override
  Future<MonthlyComplianceSummary> fetchMonthlySummary({
    required String siteId,
    required int year,
    required int month,
  }) async {
    if (throwOnFetch) {
      throw const NetworkFailure(
        message: 'Koneksi terputus saat memuat ringkasan kepatuhan.',
      );
    }
    return summaryByPeriod['$year-$month'] ??
        MonthlyComplianceSummary(
          siteId: siteId,
          year: year,
          month: month,
          totalScheduledShifts: 0,
          completedShifts: 0,
          totalCheckins: 0,
          verifiedCheckins: 0,
          flaggedCheckins: 0,
          rejectedCheckins: 0,
          manualApprovedOverrides: 0,
          manualRejectedOverrides: 0,
          openIncidentReports: 0,
          resolvedIncidentReports: 0,
          totalSosEvents: 0,
          officerStats: const <OfficerComplianceStat>[],
        );
  }

  @override
  Future<ExportFileResult> exportCheckinsCsv({
    required String siteId,
    required int year,
    required int month,
  }) async {
    csvExports += 1;
    lastExportYear = year;
    lastExportMonth = month;
    return ExportFileResult(
      fileName: 'rekap_checkin_${year}_$month.csv',
      mimeType: 'text/csv',
      bytes: Uint8List.fromList('id,status\n1,auto_verified\n'.codeUnits),
    );
  }

  @override
  Future<ExportFileResult> exportMonthlySummaryPdf({
    required String siteId,
    required int year,
    required int month,
  }) async {
    pdfExports += 1;
    lastExportYear = year;
    lastExportMonth = month;
    return ExportFileResult(
      fileName: 'ringkasan_kepatuhan_${year}_$month.pdf',
      mimeType: 'application/pdf',
      bytes: Uint8List.fromList('%PDF-1.4\n'.codeUnits),
    );
  }

  @override
  Future<MonthlyComplianceSummary> fetchPeriodSummary({
    required String siteId,
    required CompliancePeriodRange period,
  }) => fetchMonthlySummary(
    siteId: siteId,
    year: period.year ?? period.startUtc.year,
    month: period.month ?? period.startUtc.month,
  );

  @override
  Future<ExportFileResult> exportCheckinsCsvForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) => exportCheckinsCsv(
    siteId: siteId,
    year: period.year ?? period.startUtc.year,
    month: period.month ?? period.startUtc.month,
  );

  @override
  Future<ExportFileResult> exportSummaryPdfForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) => exportMonthlySummaryPdf(
    siteId: siteId,
    year: period.year ?? period.startUtc.year,
    month: period.month ?? period.startUtc.month,
  );
}

class _FakeExportFileSharer implements ExportFileSharer {
  final List<ExportFileResult> sharedFiles = <ExportFileResult>[];

  @override
  Future<void> shareFile(
    ExportFileResult file, {
    required String subject,
    required String text,
  }) async {
    sharedFiles.add(file);
  }
}

SiteMembershipWithSite _adminMembership() => SiteMembershipWithSite(
  site: Site(
    id: 'site-1',
    name: 'Perumahan Cendana',
    siteType: SiteType.perumahan,
    addressSummary: 'RW 04 Cendana',
    inviteCode: 'CNDN26',
    requireJoinApproval: true,
    centerLat: -6.2,
    centerLng: 106.8166,
    defaultGeofenceMeters: 30,
    sosEscalationMinutes: 2,
    createdBy: 'admin-1',
    createdAt: DateTime.utc(2026, 4, 1),
  ),
  membership: SiteMembership(
    id: 'mem-admin',
    siteId: 'site-1',
    userId: 'admin-1',
    role: SiteRole.admin,
    status: MembershipStatus.active,
    unitAddress: 'Sekretariat',
    joinedAt: DateTime.utc(2026, 4, 1),
  ),
);

MonthlyComplianceSummary _populatedSummary(int year, int month) =>
    MonthlyComplianceSummary(
      siteId: 'site-1',
      year: year,
      month: month,
      totalScheduledShifts: 20,
      completedShifts: 17,
      totalCheckins: 64,
      verifiedCheckins: 58,
      flaggedCheckins: 4,
      rejectedCheckins: 2,
      manualApprovedOverrides: 3,
      manualRejectedOverrides: 1,
      openIncidentReports: 2,
      resolvedIncidentReports: 5,
      totalSosEvents: 2,
      medianSosResponseSeconds: 95,
      averageSosResponseSeconds: 102,
      officerStats: const <OfficerComplianceStat>[
        OfficerComplianceStat(
          officerId: 'off-1',
          officerName: 'Petugas Jaga A',
          scheduledShifts: 10,
          verifiedCheckins: 31,
          flaggedCheckins: 2,
          rejectedCheckins: 0,
        ),
        OfficerComplianceStat(
          officerId: 'off-2',
          officerName: 'Petugas Jaga B',
          scheduledShifts: 10,
          verifiedCheckins: 27,
          flaggedCheckins: 2,
          rejectedCheckins: 2,
        ),
      ],
    );

void main() {
  testWidgets(
    'ComplianceDashboardScreen shows honest empty state for new site, then renders real metrics on 360dp Light Mode and exports CSV/PDF in Dark Mode',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final emptyRepo = _FakeComplianceRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [complianceRepositoryProvider.overrideWithValue(emptyRepo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: ComplianceDashboardScreen(
                siteId: 'site-1',
                siteName: 'Perumahan Cendana',
                initialYear: 2026,
                initialMonth: 4,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Honest empty state with zero fabricated stats.
      expect(
        find.text('Belum ada aktivitas patroli pada April 2026'),
        findsOneWidget,
      );
      expect(find.text('85%'), findsNothing);
      expect(tester.takeException(), isNull);

      // Populated real metrics + Export CSV & PDF in Dark Mode.
      final populatedRepo = _FakeComplianceRepository(
        summaryByPeriod: {'2026-4': _populatedSummary(2026, 4)},
      );
      final sharer = _FakeExportFileSharer();
      var jumpedToAudit = false;

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            complianceRepositoryProvider.overrideWithValue(populatedRepo),
            exportFileSharerProvider.overrideWithValue(sharer),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ComplianceDashboardScreen(
                siteId: 'site-1',
                siteName: 'Perumahan Cendana',
                initialYear: 2026,
                initialMonth: 4,
                onOpenAuditQueue: () => jumpedToAudit = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('85%'), findsOneWidget);
      expect(find.text('17/20 shift selesai'), findsOneWidget);
      expect(find.text('58'), findsOneWidget);
      expect(find.text('1 mnt 35 dtk'), findsOneWidget);
      expect(
        find.text('4 check-in menunggu tinjauan manual'),
        findsOneWidget,
      );
      expect(find.text('Petugas Jaga A'), findsOneWidget);

      await tester.tap(find.text('Buka Antrean Audit'));
      await tester.pumpAndSettle();
      expect(jumpedToAudit, isTrue);

      // Export PDF via ExportReportSheet.
      await tester.tap(find.text('Ekspor'));
      await tester.pumpAndSettle();
      expect(find.text('Ekspor Rekap Bulanan'), findsOneWidget);
      await tester.tap(find.text('Ekspor Ringkasan PDF'));
      await tester.pumpAndSettle();
      expect(populatedRepo.pdfExports, 1);
      expect(sharer.sharedFiles.last.mimeType, 'application/pdf');

      // Export CSV for previous month (March 2026).
      await tester.tap(find.text('Ekspor'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Bulan sebelumnya').last);
      await tester.pumpAndSettle();
      expect(find.text('Maret 2026'), findsOneWidget);
      await tester.tap(find.text('Ekspor CSV Check-In'));
      await tester.pumpAndSettle();
      expect(populatedRepo.csvExports, 1);
      expect(populatedRepo.lastExportMonth, 3);
      expect(sharer.sharedFiles.last.mimeType, 'text/csv');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Admin RoleShell 3-segment Monitor & Audit switches to Kepatuhan and jumps back to Antrean Audit, plus Error state works',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.now();
      final repo = _FakeComplianceRepository(
        summaryByPeriod: {
          '${now.year}-${now.month}': _populatedSummary(now.year, now.month),
        },
      );
      final adminMembership = _adminMembership();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMembershipProvider.overrideWithValue(adminMembership),
            complianceRepositoryProvider.overrideWithValue(repo),
            mapNetworkTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RoleShell(role: SiteRole.admin),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Kepatuhan segment on narrow 360dp phone.
      expect(find.text('Antrean Audit'), findsOneWidget);
      expect(find.text('Peta Pos'), findsOneWidget);
      expect(find.text('Kepatuhan'), findsOneWidget);

      await tester.tap(find.text('Kepatuhan'));
      await tester.pumpAndSettle();
      expect(find.text('4 check-in menunggu tinjauan manual'), findsOneWidget);

      // Jump back to Antrean Audit via CTA.
      await tester.tap(find.text('Buka Antrean Audit'));
      await tester.pumpAndSettle();
      expect(find.text('Perlu Tinjauan'), findsOneWidget);

      // Error state verification.
      final failingRepo = _FakeComplianceRepository(throwOnFetch: true);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            complianceRepositoryProvider.overrideWithValue(failingRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: ComplianceDashboardScreen(
                siteId: 'site-1',
                siteName: 'Perumahan Cendana',
                initialYear: 2026,
                initialMonth: 4,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gagal memuat ringkasan kepatuhan'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
