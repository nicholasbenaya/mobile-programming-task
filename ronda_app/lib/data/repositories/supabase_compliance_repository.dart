import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/utils/csv_exporter.dart';
import 'package:ronda_app/data/remote/dto_mappers.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/services/pdf_report_generator.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:ronda_app/domain/repositories/compliance_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Remote data source abstraction for monthly compliance aggregation and export queries.
abstract interface class ComplianceRemoteDataSource {
  Future<String> fetchSiteName(String siteId);

  Future<List<Map<String, dynamic>>> fetchMonthlySchedules({
    required String siteId,
    required DateTime startDate,
    required DateTime endDateInclusive,
  });

  Future<List<Map<String, dynamic>>> fetchMonthlyCheckins({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  });

  Future<List<Map<String, dynamic>>> fetchMonthlyIncidentReports({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  });

  Future<List<Map<String, dynamic>>> fetchMonthlySosEvents({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  });

  Future<List<Map<String, dynamic>>> fetchProfilesByIds(List<String> userIds);
}

class _SupabaseComplianceRemoteDataSource implements ComplianceRemoteDataSource {
  const _SupabaseComplianceRemoteDataSource(this._client);

  final SupabaseClient _client;

  @override
  Future<String> fetchSiteName(String siteId) async {
    final row = await _client
        .from('sites')
        .select('name')
        .eq('id', siteId)
        .single();
    return (row['name'] as String?) ?? 'Wilayah Patroli';
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlySchedules({
    required String siteId,
    required DateTime startDate,
    required DateTime endDateInclusive,
  }) async {
    final rows = await _client
        .from('patrol_schedules')
        .select('*, profiles(full_name)')
        .eq('site_id', siteId)
        .gte('shift_date', _formatIsoDate(startDate))
        .lte('shift_date', _formatIsoDate(endDateInclusive))
        .order('starts_at', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlyCheckins({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  }) async {
    final rows = await _client
        .from('patrol_checkins')
        .select(
          '*, checkpoints(code, name), officer:profiles!patrol_checkins_officer_id_fkey(full_name)',
        )
        .eq('site_id', siteId)
        .gte('captured_at_client', startUtc.toUtc().toIso8601String())
        .lt('captured_at_client', endUtcExclusive.toUtc().toIso8601String())
        .order('captured_at_client', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlyIncidentReports({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  }) async {
    final rows = await _client
        .from('incident_reports')
        .select()
        .eq('site_id', siteId)
        .gte('created_at', startUtc.toUtc().toIso8601String())
        .lt('created_at', endUtcExclusive.toUtc().toIso8601String())
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlySosEvents({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  }) async {
    final rows = await _client
        .from('sos_events')
        .select()
        .eq('site_id', siteId)
        .gte('triggered_at', startUtc.toUtc().toIso8601String())
        .lt('triggered_at', endUtcExclusive.toUtc().toIso8601String())
        .order('triggered_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    if (userIds.isEmpty) {
      return const <Map<String, dynamic>>[];
    }
    final rows = await _client
        .from('profiles')
        .select('id, full_name')
        .inFilter('id', userIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  static String _formatIsoDate(DateTime date) {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd';
  }
}

/// Supabase-backed implementation of [ComplianceRepository] computing strictly real metrics
/// and generating monthly CSV and PDF exports.
class SupabaseComplianceRepository implements ComplianceRepository {
  SupabaseComplianceRepository({
    required SupabaseClient client,
    DateTime Function()? clock,
  }) : this.withDataSource(
          remoteDataSource: _SupabaseComplianceRemoteDataSource(client),
          clock: clock,
        );

  SupabaseComplianceRepository.withDataSource({
    required ComplianceRemoteDataSource remoteDataSource,
    DateTime Function()? clock,
  })  : _remote = remoteDataSource,
        _clock = clock ?? _defaultUtcClock;

  final ComplianceRemoteDataSource _remote;
  final DateTime Function() _clock;

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  /// Pure deterministic compliance aggregator over real persisted site records.
  static MonthlyComplianceSummary computeMonthlySummary({
    required String siteId,
    required int year,
    required int month,
    required List<PatrolSchedule> schedules,
    required List<PatrolCheckin> checkins,
    required List<IncidentReport> reports,
    required List<SosEvent> sosEvents,
    Map<String, String> officerNamesById = const <String, String>{},
  }) {
    final approvedScheduleIds = <String>{
      for (final checkin in checkins)
        if (checkin.scheduleId != null && checkin.effectiveStatus.isApproved)
          checkin.scheduleId!,
    };

    var totalScheduledShifts = 0;
    var completedShifts = 0;
    final officerMap = <String, _OfficerAccumulator>{};

    _OfficerAccumulator accFor(String officerId, String? candidateName) {
      final existing = officerMap[officerId];
      if (existing != null) {
        if (existing.name == officerId &&
            candidateName != null &&
            candidateName.trim().isNotEmpty) {
          existing.name = candidateName.trim();
        }
        return existing;
      }
      final resolvedName =
          (candidateName != null && candidateName.trim().isNotEmpty)
              ? candidateName.trim()
              : (officerNamesById[officerId] ?? officerId);
      final created = _OfficerAccumulator(officerId: officerId, name: resolvedName);
      officerMap[officerId] = created;
      return created;
    }

    for (final schedule in schedules) {
      if (schedule.status == ScheduleStatus.swapped) {
        continue;
      }
      totalScheduledShifts++;
      if (schedule.status == ScheduleStatus.completed ||
          (schedule.status == ScheduleStatus.scheduled &&
              approvedScheduleIds.contains(schedule.id))) {
        completedShifts++;
      }
      accFor(schedule.officerId, schedule.officerName).scheduledShifts++;
    }

    var verifiedCheckins = 0;
    var flaggedCheckins = 0;
    var rejectedCheckins = 0;
    var manualApprovedOverrides = 0;
    var manualRejectedOverrides = 0;

    for (final checkin in checkins) {
      final officerAcc = accFor(checkin.officerId, checkin.officerName);
      if (checkin.effectiveStatus.isApproved) {
        verifiedCheckins++;
        officerAcc.verifiedCheckins++;
      } else if (checkin.effectiveStatus.needsReview) {
        flaggedCheckins++;
        officerAcc.flaggedCheckins++;
      } else if (checkin.effectiveStatus.isRejected) {
        rejectedCheckins++;
        officerAcc.rejectedCheckins++;
      }

      if (checkin.manualStatus == ManualReviewStatus.manualApproved) {
        manualApprovedOverrides++;
      } else if (checkin.manualStatus == ManualReviewStatus.manualRejected) {
        manualRejectedOverrides++;
      }
    }

    var openIncidentReports = 0;
    var resolvedIncidentReports = 0;
    for (final report in reports) {
      if (report.status == IncidentStatus.open ||
          report.status == IncidentStatus.inProgress) {
        openIncidentReports++;
      } else if (report.status == IncidentStatus.resolved) {
        resolvedIncidentReports++;
      }
    }

    final responseSeconds = <double>[];
    for (final event in sosEvents) {
      if (event.status == SosStatus.cancelledFalseAlarm) {
        continue;
      }
      final duration = event.responseDuration;
      if (duration != null && !duration.isNegative) {
        responseSeconds.add(duration.inMilliseconds / 1000.0);
      }
    }
    responseSeconds.sort();

    double? medianSosResponseSeconds;
    double? averageSosResponseSeconds;
    if (responseSeconds.isNotEmpty) {
      final mid = responseSeconds.length ~/ 2;
      medianSosResponseSeconds = responseSeconds.length.isOdd
          ? responseSeconds[mid]
          : (responseSeconds[mid - 1] + responseSeconds[mid]) / 2.0;

      final sum = responseSeconds.fold<double>(0.0, (acc, v) => acc + v);
      averageSosResponseSeconds = sum / responseSeconds.length;
    }

    final officerStats = officerMap.values
        .map(
          (a) => OfficerComplianceStat(
            officerId: a.officerId,
            officerName: a.name,
            scheduledShifts: a.scheduledShifts,
            verifiedCheckins: a.verifiedCheckins,
            flaggedCheckins: a.flaggedCheckins,
            rejectedCheckins: a.rejectedCheckins,
          ),
        )
        .toList()
      ..sort(
        (a, b) => a.officerName
            .toLowerCase()
            .compareTo(b.officerName.toLowerCase()),
      );

    return MonthlyComplianceSummary(
      siteId: siteId,
      year: year,
      month: month,
      totalScheduledShifts: totalScheduledShifts,
      completedShifts: completedShifts,
      totalCheckins: checkins.length,
      verifiedCheckins: verifiedCheckins,
      flaggedCheckins: flaggedCheckins,
      rejectedCheckins: rejectedCheckins,
      manualApprovedOverrides: manualApprovedOverrides,
      manualRejectedOverrides: manualRejectedOverrides,
      openIncidentReports: openIncidentReports,
      resolvedIncidentReports: resolvedIncidentReports,
      totalSosEvents: sosEvents.length,
      medianSosResponseSeconds: medianSosResponseSeconds,
      averageSosResponseSeconds: averageSosResponseSeconds,
      officerStats: List<OfficerComplianceStat>.unmodifiable(officerStats),
    );
  }

  @override
  Future<MonthlyComplianceSummary> fetchMonthlySummary({
    required String siteId,
    required int year,
    required int month,
  }) async {
    final period = _validateAndBuildPeriod(year: year, month: month);
    try {
      final bundle = await _loadMonthlyBundle(
        siteId: siteId,
        year: year,
        month: month,
        period: period,
      );
      return bundle.summary;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<ExportFileResult> exportCheckinsCsv({
    required String siteId,
    required int year,
    required int month,
  }) async {
    final period = _validateAndBuildPeriod(year: year, month: month);
    try {
      final siteNameFuture = _remote.fetchSiteName(siteId);
      final checkinRowsFuture = _remote.fetchMonthlyCheckins(
        siteId: siteId,
        startUtc: period.startUtc,
        endUtcExclusive: period.endUtcExclusive,
      );
      final siteName = await siteNameFuture;
      final checkinRows = await checkinRowsFuture;
      final checkins = checkinRows
          .map(DtoMappers.patrolCheckinFromMap)
          .toList(growable: false);

      return CsvExporter.exportPatrolCheckinsCsv(
        siteName: siteName,
        year: year,
        month: month,
        checkins: checkins,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  /// Exports monthly non-SOS incident reports to CSV with hydrated profile names.
  Future<ExportFileResult> exportIncidentReportsCsv({
    required String siteId,
    required int year,
    required int month,
  }) async {
    final period = _validateAndBuildPeriod(year: year, month: month);
    try {
      final siteNameFuture = _remote.fetchSiteName(siteId);
      final reportRowsFuture = _remote.fetchMonthlyIncidentReports(
        siteId: siteId,
        startUtc: period.startUtc,
        endUtcExclusive: period.endUtcExclusive,
      );
      final siteName = await siteNameFuture;
      final reportRows = await reportRowsFuture;

      final profileIds = <String>{};
      for (final row in reportRows) {
        final reporterId = row['reporter_id'];
        if (reporterId is String && reporterId.isNotEmpty) {
          profileIds.add(reporterId);
        }
        final handledBy = row['handled_by'];
        if (handledBy is String && handledBy.isNotEmpty) {
          profileIds.add(handledBy);
        }
      }
      final names = await _fetchProfileNames(profileIds.toList(growable: false));
      final hydratedReports = reportRows.map((row) {
        final enriched = Map<String, dynamic>.from(row);
        final reporterId = row['reporter_id'];
        if (reporterId is String && names.containsKey(reporterId)) {
          enriched['reporter_name'] ??= names[reporterId];
        }
        final handledBy = row['handled_by'];
        if (handledBy is String && names.containsKey(handledBy)) {
          enriched['handled_by_name'] ??= names[handledBy];
        }
        return DtoMappers.incidentReportFromMap(enriched);
      }).toList(growable: false);

      return CsvExporter.exportIncidentReportsCsv(
        siteName: siteName,
        year: year,
        month: month,
        reports: hydratedReports,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  /// Exports monthly SOS emergency history to CSV with hydrated profile names.
  Future<ExportFileResult> exportSosHistoryCsv({
    required String siteId,
    required int year,
    required int month,
  }) async {
    final period = _validateAndBuildPeriod(year: year, month: month);
    try {
      final siteNameFuture = _remote.fetchSiteName(siteId);
      final sosRowsFuture = _remote.fetchMonthlySosEvents(
        siteId: siteId,
        startUtc: period.startUtc,
        endUtcExclusive: period.endUtcExclusive,
      );
      final siteName = await siteNameFuture;
      final sosRows = await sosRowsFuture;

      final profileIds = <String>{};
      for (final row in sosRows) {
        final reporterId = row['reporter_id'];
        if (reporterId is String && reporterId.isNotEmpty) {
          profileIds.add(reporterId);
        }
        final responderId = row['responder_id'];
        if (responderId is String && responderId.isNotEmpty) {
          profileIds.add(responderId);
        }
      }
      final names = await _fetchProfileNames(profileIds.toList(growable: false));
      final hydratedEvents = sosRows.map((row) {
        final enriched = Map<String, dynamic>.from(row);
        final reporterId = row['reporter_id'];
        if (reporterId is String && names.containsKey(reporterId)) {
          enriched['reporter_name'] ??= names[reporterId];
        }
        final responderId = row['responder_id'];
        if (responderId is String && names.containsKey(responderId)) {
          enriched['responder_name'] ??= names[responderId];
        }
        return DtoMappers.sosEventFromMap(enriched);
      }).toList(growable: false);

      return CsvExporter.exportSosHistoryCsv(
        siteName: siteName,
        year: year,
        month: month,
        sosEvents: hydratedEvents,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<ExportFileResult> exportMonthlySummaryPdf({
    required String siteId,
    required int year,
    required int month,
  }) async {
    final period = _validateAndBuildPeriod(year: year, month: month);
    try {
      final siteNameFuture = _remote.fetchSiteName(siteId);
      final bundleFuture = _loadMonthlyBundle(
        siteId: siteId,
        year: year,
        month: month,
        period: period,
      );
      final siteName = await siteNameFuture;
      final bundle = await bundleFuture;

      return await PdfReportGenerator.generateMonthlySummaryPdf(
        siteName: siteName,
        summary: bundle.summary,
        recentCheckins: bundle.checkins,
        generatedAtUtc: _clock().toUtc(),
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<MonthlyComplianceSummary> fetchPeriodSummary({
    required String siteId,
    required CompliancePeriodRange period,
  }) {
    final targetYear = period.year ?? period.startUtc.year;
    final targetMonth = period.month ?? period.startUtc.month;
    return fetchMonthlySummary(
      siteId: siteId,
      year: targetYear,
      month: targetMonth,
    );
  }

  @override
  Future<ExportFileResult> exportCheckinsCsvForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) {
    final targetYear = period.year ?? period.startUtc.year;
    final targetMonth = period.month ?? period.startUtc.month;
    return exportCheckinsCsv(
      siteId: siteId,
      year: targetYear,
      month: targetMonth,
    );
  }

  @override
  Future<ExportFileResult> exportSummaryPdfForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) {
    final targetYear = period.year ?? period.startUtc.year;
    final targetMonth = period.month ?? period.startUtc.month;
    return exportMonthlySummaryPdf(
      siteId: siteId,
      year: targetYear,
      month: targetMonth,
    );
  }

  Future<({MonthlyComplianceSummary summary, List<PatrolCheckin> checkins})>
      _loadMonthlyBundle({
    required String siteId,
    required int year,
    required int month,
    required ({
      DateTime startUtc,
      DateTime endUtcExclusive,
      DateTime endDateInclusive,
    }) period,
  }) async {
    final scheduleFuture = _remote.fetchMonthlySchedules(
      siteId: siteId,
      startDate: period.startUtc,
      endDateInclusive: period.endDateInclusive,
    );
    final checkinFuture = _remote.fetchMonthlyCheckins(
      siteId: siteId,
      startUtc: period.startUtc,
      endUtcExclusive: period.endUtcExclusive,
    );
    final reportFuture = _remote.fetchMonthlyIncidentReports(
      siteId: siteId,
      startUtc: period.startUtc,
      endUtcExclusive: period.endUtcExclusive,
    );
    final sosFuture = _remote.fetchMonthlySosEvents(
      siteId: siteId,
      startUtc: period.startUtc,
      endUtcExclusive: period.endUtcExclusive,
    );

    final results = await Future.wait<List<Map<String, dynamic>>>(<
        Future<List<Map<String, dynamic>>>>[
      scheduleFuture,
      checkinFuture,
      reportFuture,
      sosFuture,
    ]);

    final schedules = results[0]
        .map(DtoMappers.patrolScheduleFromMap)
        .toList(growable: false);
    final checkins = results[1]
        .map(DtoMappers.patrolCheckinFromMap)
        .toList(growable: false);
    final reports = results[2]
        .map(DtoMappers.incidentReportFromMap)
        .toList(growable: false);
    final sosEvents = results[3]
        .map(DtoMappers.sosEventFromMap)
        .toList(growable: false);

    final missingNameOfficerIds = <String>{
      for (final s in schedules)
        if (s.officerName == null || s.officerName!.isEmpty) s.officerId,
      for (final c in checkins)
        if (c.officerName == null || c.officerName!.isEmpty) c.officerId,
    };
    final officerNamesById =
        await _fetchProfileNames(missingNameOfficerIds.toList(growable: false));

    final summary = computeMonthlySummary(
      siteId: siteId,
      year: year,
      month: month,
      schedules: schedules,
      checkins: checkins,
      reports: reports,
      sosEvents: sosEvents,
      officerNamesById: officerNamesById,
    );

    return (summary: summary, checkins: checkins);
  }

  Future<Map<String, String>> _fetchProfileNames(List<String> userIds) async {
    if (userIds.isEmpty) {
      return const <String, String>{};
    }
    final rows = await _remote.fetchProfilesByIds(userIds);
    return <String, String>{
      for (final row in rows)
        if (row['id'] is String && row['full_name'] is String)
          row['id'] as String: row['full_name'] as String,
    };
  }

  static ({
    DateTime startUtc,
    DateTime endUtcExclusive,
    DateTime endDateInclusive,
  }) _validateAndBuildPeriod({
    required int year,
    required int month,
  }) {
    if (year < 2020 || year > 2100 || month < 1 || month > 12) {
      throw const ValidationFailure(
        message: 'Periode bulan atau tahun laporan tidak valid.',
        code: 'COMPLIANCE_INVALID_PERIOD',
      );
    }
    final startUtc = DateTime.utc(year, month, 1);
    final endUtcExclusive =
        month == 12 ? DateTime.utc(year + 1, 1, 1) : DateTime.utc(year, month + 1, 1);
    final endDateInclusive = endUtcExclusive.subtract(const Duration(days: 1));
    return (
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
      endDateInclusive: endDateInclusive,
    );
  }
}

class _OfficerAccumulator {
  _OfficerAccumulator({required this.officerId, required this.name});

  final String officerId;
  String name;
  int scheduledShifts = 0;
  int verifiedCheckins = 0;
  int flaggedCheckins = 0;
  int rejectedCheckins = 0;
}
