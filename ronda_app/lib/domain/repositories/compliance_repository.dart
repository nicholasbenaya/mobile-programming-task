import 'package:ronda_app/domain/models/compliance.dart';

/// Contract for real persisted compliance analytics and monthly CSV/PDF export.
abstract interface class ComplianceRepository {
  Future<MonthlyComplianceSummary> fetchMonthlySummary({
    required String siteId,
    required int year,
    required int month,
  });

  Future<ExportFileResult> exportCheckinsCsv({
    required String siteId,
    required int year,
    required int month,
  });

  Future<ExportFileResult> exportMonthlySummaryPdf({
    required String siteId,
    required int year,
    required int month,
  });

  Future<MonthlyComplianceSummary> fetchPeriodSummary({
    required String siteId,
    required CompliancePeriodRange period,
  });

  Future<ExportFileResult> exportCheckinsCsvForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  });

  Future<ExportFileResult> exportSummaryPdfForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  });
}
