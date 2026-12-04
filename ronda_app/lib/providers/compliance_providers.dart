import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/supabase_compliance_repository.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/domain/repositories/compliance_repository.dart';
import 'package:share_plus/share_plus.dart';

/// Abstraction for sharing exported CSV/PDF files via the native OS share sheet.
abstract interface class ExportFileSharer {
  Future<void> shareFile(
    ExportFileResult file, {
    required String subject,
    required String text,
  });
}

class SharePlusExportSharer implements ExportFileSharer {
  const SharePlusExportSharer();

  @override
  Future<void> shareFile(
    ExportFileResult file, {
    required String subject,
    required String text,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeName = file.fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final target = File(p.join(dir.path, safeName));
    await target.writeAsBytes(file.bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(target.path, mimeType: file.mimeType)],
        subject: subject,
        text: text,
      ),
    );
  }
}

/// Safe fallback repository when Supabase runtime config is absent (headless widget tests).
class UnconfiguredComplianceRepository implements ComplianceRepository {
  const UnconfiguredComplianceRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message: 'Layanan rekap kepatuhan belum terhubung ke server Supabase.',
        code: 'COMPLIANCE_BACKEND_NOT_WIRED',
      );

  @override
  Future<MonthlyComplianceSummary> fetchMonthlySummary({
    required String siteId,
    required int year,
    required int month,
  }) async {
    return MonthlyComplianceSummary(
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
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<ExportFileResult> exportMonthlySummaryPdf({
    required String siteId,
    required int year,
    required int month,
  }) => Future.error(_notConfiguredFailure);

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
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<ExportFileResult> exportSummaryPdfForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) => Future.error(_notConfiguredFailure);
}

final complianceRepositoryProvider = Provider<ComplianceRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredComplianceRepository();
  }
  try {
    return SupabaseComplianceRepository(
      client: ref.watch(supabaseClientProvider),
    );
  } on ConfigurationFailure {
    return const UnconfiguredComplianceRepository();
  }
});

final exportFileSharerProvider = Provider<ExportFileSharer>(
  (ref) => const SharePlusExportSharer(),
);

/// Immutable value-equality query key for [monthlyComplianceProvider].
class CompliancePeriodKey {
  const CompliancePeriodKey({
    required this.siteId,
    required this.year,
    required this.month,
  });

  final String siteId;
  final int year;
  final int month;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompliancePeriodKey &&
          other.siteId == siteId &&
          other.year == year &&
          other.month == month;

  @override
  int get hashCode => Object.hash(siteId, year, month);
}

final monthlyComplianceProvider =
    FutureProvider.family<MonthlyComplianceSummary, CompliancePeriodKey>(
      (ref, key) => ref
          .watch(complianceRepositoryProvider)
          .fetchMonthlySummary(
            siteId: key.siteId,
            year: key.year,
            month: key.month,
          ),
    );

typedef ComplianceRangeQuery = ({String siteId, CompliancePeriodRange period});

final periodComplianceProvider =
    FutureProvider.family<MonthlyComplianceSummary, ComplianceRangeQuery>((
      ref,
      query,
    ) {
      final repo = ref.watch(complianceRepositoryProvider);
      if (query.period.preset == CompliancePeriodPreset.monthly &&
          query.period.year != null &&
          query.period.month != null) {
        return repo.fetchMonthlySummary(
          siteId: query.siteId,
          year: query.period.year!,
          month: query.period.month!,
        );
      }
      return repo.fetchPeriodSummary(
        siteId: query.siteId,
        period: query.period,
      );
    });

class ComplianceExportController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<ExportFileResult> exportCsv({
    required String siteId,
    required String siteName,
    required int year,
    required int month,
  }) => _runExport(
    fetchFile: () => ref
        .read(complianceRepositoryProvider)
        .exportCheckinsCsv(siteId: siteId, year: year, month: month),
    subject: 'Rekap CSV Check-In $siteName ($month/$year)',
    text: 'Data check-in patroli $siteName periode $month/$year.',
  );

  Future<ExportFileResult> exportPdf({
    required String siteId,
    required String siteName,
    required int year,
    required int month,
  }) => _runExport(
    fetchFile: () => ref
        .read(complianceRepositoryProvider)
        .exportMonthlySummaryPdf(siteId: siteId, year: year, month: month),
    subject: 'Ringkasan Kepatuhan PDF $siteName ($month/$year)',
    text: 'Laporan kepatuhan patroli bulanan $siteName periode $month/$year.',
  );

  Future<ExportFileResult> exportCsvForPeriod({
    required String siteId,
    required String siteName,
    required CompliancePeriodRange period,
  }) {
    if (period.preset == CompliancePeriodPreset.monthly &&
        period.year != null &&
        period.month != null) {
      return exportCsv(
        siteId: siteId,
        siteName: siteName,
        year: period.year!,
        month: period.month!,
      );
    }
    return _runExport(
      fetchFile: () => ref
          .read(complianceRepositoryProvider)
          .exportCheckinsCsvForPeriod(siteId: siteId, period: period),
      subject: 'Rekap CSV Check-In $siteName (${period.label})',
      text: 'Data check-in patroli $siteName periode ${period.label}.',
    );
  }

  Future<ExportFileResult> exportPdfForPeriod({
    required String siteId,
    required String siteName,
    required CompliancePeriodRange period,
  }) {
    if (period.preset == CompliancePeriodPreset.monthly &&
        period.year != null &&
        period.month != null) {
      return exportPdf(
        siteId: siteId,
        siteName: siteName,
        year: period.year!,
        month: period.month!,
      );
    }
    return _runExport(
      fetchFile: () => ref
          .read(complianceRepositoryProvider)
          .exportSummaryPdfForPeriod(siteId: siteId, period: period),
      subject: 'Ringkasan Kepatuhan PDF $siteName (${period.label})',
      text: 'Laporan kepatuhan patroli $siteName periode ${period.label}.',
    );
  }

  Future<ExportFileResult> _runExport({
    required Future<ExportFileResult> Function() fetchFile,
    required String subject,
    required String text,
  }) async {
    state = const AsyncLoading();
    try {
      final result = await fetchFile();
      await ref
          .read(exportFileSharerProvider)
          .shareFile(result, subject: subject, text: text);
      state = const AsyncData(null);
      return result;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}

final complianceExportControllerProvider =
    NotifierProvider<ComplianceExportController, AsyncValue<void>>(
      ComplianceExportController.new,
    );

/// Formats an optional response duration in seconds into concise Bahasa Indonesia.
String formatSosResponseDuration(double? seconds) {
  if (seconds == null || seconds.isNaN || seconds < 0) {
    return 'Belum ada data';
  }
  final rounded = seconds.round();
  if (rounded < 60) {
    return '$rounded dtk';
  }
  final mins = rounded ~/ 60;
  final rem = rounded % 60;
  return rem == 0 ? '$mins mnt' : '$mins mnt $rem dtk';
}

/// Returns true when a site has no persisted operational activity in the selected month.
bool isComplianceSummaryEmpty(MonthlyComplianceSummary summary) {
  return summary.totalScheduledShifts == 0 &&
      summary.totalCheckins == 0 &&
      summary.openIncidentReports == 0 &&
      summary.resolvedIncidentReports == 0 &&
      summary.totalSosEvents == 0;
}
