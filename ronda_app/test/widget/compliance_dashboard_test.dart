import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/domain/repositories/compliance_repository.dart';
import 'package:ronda_app/presentation/admin/compliance_dashboard_screen.dart';
import 'package:ronda_app/presentation/shared/v3_round_bar_chart.dart';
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
  CompliancePeriodRange? lastExportPeriod;

  @override
  Future<MonthlyComplianceSummary> fetchMonthlySummary({required String siteId, required int year, required int month}) async {
    if (throwOnFetch) {
      throw const NetworkFailure(message: 'Koneksi terputus saat memuat ringkasan kepatuhan.');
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
  Future<ExportFileResult> exportCheckinsCsv({required String siteId, required int year, required int month}) async =>
      exportCheckinsCsvForPeriod(siteId: siteId, period: CompliancePeriodRange.monthly(year: year, month: month));

  @override
  Future<ExportFileResult> exportMonthlySummaryPdf({required String siteId, required int year, required int month}) async =>
      exportSummaryPdfForPeriod(siteId: siteId, period: CompliancePeriodRange.monthly(year: year, month: month));

  @override
  Future<MonthlyComplianceSummary> fetchPeriodSummary({required String siteId, required CompliancePeriodRange period}) =>
      fetchMonthlySummary(siteId: siteId, year: period.year ?? period.startUtc.year, month: period.month ?? period.startUtc.month);

  @override
  Future<ExportFileResult> exportCheckinsCsvForPeriod({required String siteId, required CompliancePeriodRange period}) async {
    csvExports += 1;
    lastExportPeriod = period;
    return ExportFileResult(
      fileName: 'rekap_${period.preset.value}.csv',
      mimeType: 'text/csv',
      bytes: Uint8List.fromList('id,status\n1,auto_verified\n'.codeUnits),
    );
  }

  @override
  Future<ExportFileResult> exportSummaryPdfForPeriod({required String siteId, required CompliancePeriodRange period}) async {
    pdfExports += 1;
    lastExportPeriod = period;
    return ExportFileResult(
      fileName: 'ringkasan_${period.preset.value}.pdf',
      mimeType: 'application/pdf',
      bytes: Uint8List.fromList('%PDF-1.4\n'.codeUnits),
    );
  }
}

class _FakeExportFileSharer implements ExportFileSharer {
  final List<ExportFileResult> sharedFiles = <ExportFileResult>[];

  @override
  Future<void> shareFile(ExportFileResult file, {required String subject, required String text}) async {
    sharedFiles.add(file);
  }
}

MonthlyComplianceSummary _populatedSummary(int year, int month) => MonthlyComplianceSummary(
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
  roundBuckets: <RoundComplianceBucket>[
    RoundComplianceBucket(
      windowStartUtc: DateTime.utc(2026, 4, 21, 14),
      windowEndUtc: DateTime.utc(2026, 4, 21, 15),
      label: '21:00',
      isPeakNight: false,
      totalTargetCount: 16,
      verifiedTargetCount: 14,
      missedTargetCount: 2,
    ),
    RoundComplianceBucket(
      windowStartUtc: DateTime.utc(2026, 4, 21, 16),
      windowEndUtc: DateTime.utc(2026, 4, 21, 17),
      label: '23:00',
      isPeakNight: true,
      totalTargetCount: 16,
      verifiedTargetCount: 16,
      missedTargetCount: 0,
    ),
    RoundComplianceBucket(
      windowStartUtc: DateTime.utc(2026, 4, 21, 18),
      windowEndUtc: DateTime.utc(2026, 4, 21, 19),
      label: '01:00',
      isPeakNight: true,
      totalTargetCount: 16,
      verifiedTargetCount: 14,
      missedTargetCount: 2,
    ),
    RoundComplianceBucket(
      windowStartUtc: DateTime.utc(2026, 4, 21, 20),
      windowEndUtc: DateTime.utc(2026, 4, 21, 21),
      label: '03:00',
      isPeakNight: true,
      totalTargetCount: 16,
      verifiedTargetCount: 14,
      missedTargetCount: 2,
    ),
  ],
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
    'ComplianceDashboardScreen renders honest empty state, V3RoundBarChart metrics in Dark Mode, and Bulanan + On-Demand CSV/PDF exports',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 1. Honest empty state (zero fabricated stats).
      final emptyRepo = _FakeComplianceRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [complianceRepositoryProvider.overrideWithValue(emptyRepo)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: ComplianceDashboardScreen(siteId: 'site-1', siteName: 'Perumahan Cendana', initialYear: 2026, initialMonth: 4),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada aktivitas patroli pada April 2026'), findsOneWidget);
      expect(find.text('85%'), findsNothing);
      expect(tester.takeException(), isNull);

      // 2. Populated V3 metrics + V3RoundBarChart + Bulanan & On-Demand exports.
      final populatedRepo = _FakeComplianceRepository(summaryByPeriod: {'2026-4': _populatedSummary(2026, 4)});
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

      expect(find.byType(V3RoundBarChart), findsOneWidget);
      expect(find.text('85%'), findsOneWidget);
      expect(find.text('17/20 shift selesai'), findsOneWidget);
      expect(find.text('58'), findsOneWidget);
      expect(find.text('1 mnt 35 dtk'), findsOneWidget);
      expect(find.text('4 check-in menunggu tinjauan manual'), findsOneWidget);
      expect(find.text('Petugas Jaga A'), findsOneWidget);

      await tester.tap(find.text('Buka Antrean Audit'));
      await tester.pumpAndSettle();
      expect(jumpedToAudit, isTrue);

      // Monthly PDF export.
      await tester.tap(find.text('Ekspor'));
      await tester.pumpAndSettle();
      expect(find.text('Ekspor Laporan Patroli'), findsOneWidget);
      await tester.tap(find.text('Ekspor Ringkasan PDF'));
      await tester.pumpAndSettle();
      expect(populatedRepo.pdfExports, 1);
      expect(populatedRepo.lastExportPeriod?.preset, CompliancePeriodPreset.monthly);
      expect(sharer.sharedFiles.last.mimeType, 'application/pdf');

      // On-Demand CSV export (Shift Malam Ini).
      await tester.tap(find.text('Ekspor'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Shift Malam Ini'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ekspor CSV Check-In'));
      await tester.pumpAndSettle();
      expect(populatedRepo.csvExports, 1);
      expect(populatedRepo.lastExportPeriod?.preset, CompliancePeriodPreset.activeShift);
      expect(sharer.sharedFiles.last.mimeType, 'text/csv');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ComplianceDashboardScreen renders honest Error state with retry action', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final failingRepo = _FakeComplianceRepository(throwOnFetch: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [complianceRepositoryProvider.overrideWithValue(failingRepo)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: ComplianceDashboardScreen(siteId: 'site-1', siteName: 'Perumahan Cendana', initialYear: 2026, initialMonth: 4),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gagal memuat ringkasan kepatuhan'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
