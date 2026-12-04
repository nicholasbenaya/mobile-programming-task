import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/utils/csv_exporter.dart';
import 'package:ronda_app/data/remote/dto_mappers.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/services/pdf_report_generator.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:ronda_app/domain/repositories/compliance_repository.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Remote data source abstraction for monthly and on-demand compliance aggregation and export queries.
abstract interface class ComplianceRemoteDataSource {
  Future<String> fetchSiteName(String siteId);

  Future<Map<String, dynamic>?> fetchSiteConfigRow(String siteId);

  Future<List<Map<String, dynamic>>> fetchSiteCheckpoints(String siteId);

  Future<List<Map<String, dynamic>>> fetchSiteEmptyHouseWatches({
    required String siteId,
    required DateTime startDate,
    required DateTime endDateInclusive,
  });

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
  Future<Map<String, dynamic>?> fetchSiteConfigRow(String siteId) {
    return _client
        .from('sites')
        .select(
          'name, normal_round_minutes, peak_night_start_hour, peak_night_end_hour, peak_round_minutes',
        )
        .eq('id', siteId)
        .maybeSingle();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSiteCheckpoints(String siteId) async {
    final rows = await _client
        .from('checkpoints')
        .select()
        .eq('site_id', siteId)
        .eq('is_active', true)
        .order('code', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSiteEmptyHouseWatches({
    required String siteId,
    required DateTime startDate,
    required DateTime endDateInclusive,
  }) async {
    final rows = await _client
        .from('empty_house_watches')
        .select()
        .eq('site_id', siteId)
        .eq('status', EmptyHouseStatus.active.value)
        .lte('start_date', _formatIsoDate(endDateInclusive))
        .gte('end_date', _formatIsoDate(startDate));
    return List<Map<String, dynamic>>.from(rows);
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
          '*, checkpoints(code, name), empty_house_watches(house_label), officer:profiles!patrol_checkins_officer_id_fkey(full_name)',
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
    CompliancePeriodRange? periodRange,
    List<Checkpoint> checkpoints = const <Checkpoint>[],
    List<EmptyHouseWatch> emptyHouseWatches = const <EmptyHouseWatch>[],
    PatrolRoundConfig roundConfig = const PatrolRoundConfig(),
    DateTime? nowUtc,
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

    var roundBuckets = const <RoundComplianceBucket>[];
    var totalRoundsEvaluated = 0;
    var completedRounds = 0;

    final hasPatrolTargets = checkpoints.any((c) => c.isActive) ||
        emptyHouseWatches.any((w) => w.status == EmptyHouseStatus.active);
    if (periodRange != null && hasPatrolTargets) {
      final evaluations = PatrolRoundEngine.evaluateRange(
        startUtc: periodRange.startUtc,
        endUtcExclusive: periodRange.endUtcExclusive,
        checkpoints: checkpoints,
        emptyHouseWatches: emptyHouseWatches,
        checkins: checkins,
        nowUtc: (nowUtc ?? periodRange.endUtcExclusive).toUtc(),
        config: roundConfig,
      );

      final activeBuckets = <RoundComplianceBucket>[];
      for (final evaluation in evaluations) {
        if (evaluation.totalTargetCount == 0 ||
            evaluation.status == PatrolRoundStatus.upcoming) {
          continue;
        }
        activeBuckets.add(evaluation.toComplianceBucket());
        if (evaluation.status == PatrolRoundStatus.completed ||
            evaluation.status == PatrolRoundStatus.missed) {
          totalRoundsEvaluated++;
          if (evaluation.status == PatrolRoundStatus.completed) {
            completedRounds++;
          }
        }
      }
      roundBuckets = List<RoundComplianceBucket>.unmodifiable(activeBuckets);
    }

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
      periodRange: periodRange,
      roundBuckets: roundBuckets,
      totalRoundsEvaluated: totalRoundsEvaluated,
      completedRounds: completedRounds,
    );
  }

  @override
  Future<MonthlyComplianceSummary> fetchMonthlySummary({
    required String siteId,
    required int year,
    required int month,
  }) async {
    final period = _validateAndBuildMonthlyRange(year: year, month: month);
    return fetchPeriodSummary(siteId: siteId, period: period);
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
    final period = _validateAndBuildMonthlyRange(year: year, month: month);
    return exportSummaryPdfForPeriod(siteId: siteId, period: period);
  }

  @override
  Future<MonthlyComplianceSummary> fetchPeriodSummary({
    required String siteId,
    required CompliancePeriodRange period,
  }) async {
    _validatePeriodRange(period);
    try {
      final bundle = await _loadPeriodBundle(siteId: siteId, period: period);
      return bundle.summary;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<ExportFileResult> exportCheckinsCsvForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) async {
    _validatePeriodRange(period);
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

      return CsvExporter.exportPatrolCheckinsCsvForPeriod(
        siteName: siteName,
        period: period,
        checkins: checkins,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<ExportFileResult> exportSummaryPdfForPeriod({
    required String siteId,
    required CompliancePeriodRange period,
  }) async {
    _validatePeriodRange(period);
    try {
      final siteNameFuture = _remote.fetchSiteName(siteId);
      final bundleFuture = _loadPeriodBundle(siteId: siteId, period: period);
      final siteName = await siteNameFuture;
      final bundle = await bundleFuture;

      return await PdfReportGenerator.generatePeriodSummaryPdf(
        siteName: siteName,
        period: period,
        summary: bundle.summary,
        recentCheckins: bundle.checkins,
        generatedAtUtc: _clock().toUtc(),
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  /// Convenience wrapper supporting either a [CompliancePeriodRange] or raw UTC range bounds.
  Future<ExportFileResult> exportRangeCheckinsCsv({
    required String siteId,
    CompliancePeriodRange? period,
    DateTime? startUtc,
    DateTime? endUtcExclusive,
    String? label,
  }) {
    final resolved = _resolveRangeInput(
      period: period,
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
      label: label,
    );
    return exportCheckinsCsvForPeriod(siteId: siteId, period: resolved);
  }

  /// Convenience wrapper supporting either a [CompliancePeriodRange] or raw UTC range bounds.
  Future<ExportFileResult> exportRangeSummaryPdf({
    required String siteId,
    CompliancePeriodRange? period,
    DateTime? startUtc,
    DateTime? endUtcExclusive,
    String? label,
  }) {
    final resolved = _resolveRangeInput(
      period: period,
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
      label: label,
    );
    return exportSummaryPdfForPeriod(siteId: siteId, period: resolved);
  }

  Future<({MonthlyComplianceSummary summary, List<PatrolCheckin> checkins})>
      _loadPeriodBundle({
    required String siteId,
    required CompliancePeriodRange period,
  }) async {
    final startUtc = period.startUtc.toUtc();
    final endUtcExclusive = period.endUtcExclusive.toUtc();
    final startDate = DateTime.utc(startUtc.year, startUtc.month, startUtc.day);
    final lastInstant = endUtcExclusive.subtract(
      const Duration(milliseconds: 1),
    );
    final endDateInclusive = DateTime.utc(
      lastInstant.year,
      lastInstant.month,
      lastInstant.day,
    );

    final scheduleFuture = _remote.fetchMonthlySchedules(
      siteId: siteId,
      startDate: startDate,
      endDateInclusive: endDateInclusive,
    );
    final checkinFuture = _remote.fetchMonthlyCheckins(
      siteId: siteId,
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
    );
    final reportFuture = _remote.fetchMonthlyIncidentReports(
      siteId: siteId,
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
    );
    final sosFuture = _remote.fetchMonthlySosEvents(
      siteId: siteId,
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
    );
    final siteConfigFuture = _remote.fetchSiteConfigRow(siteId);
    final checkpointsFuture = _remote.fetchSiteCheckpoints(siteId);
    final emptyHouseFuture = _remote.fetchSiteEmptyHouseWatches(
      siteId: siteId,
      startDate: startDate,
      endDateInclusive: endDateInclusive,
    );

    final listResults = await Future.wait<List<Map<String, dynamic>>>(<
        Future<List<Map<String, dynamic>>>>[
      scheduleFuture,
      checkinFuture,
      reportFuture,
      sosFuture,
      checkpointsFuture,
      emptyHouseFuture,
    ]);
    final siteConfigRow = await siteConfigFuture;

    final allSchedules = listResults[0]
        .map(DtoMappers.patrolScheduleFromMap)
        .toList(growable: false);
    final schedules = period.preset == CompliancePeriodPreset.monthly
        ? allSchedules
        : allSchedules
            .where(
              (s) =>
                  s.startsAt.toUtc().isBefore(endUtcExclusive) &&
                  s.endsAt.toUtc().isAfter(startUtc),
            )
            .toList(growable: false);
    final checkins = listResults[1]
        .map(DtoMappers.patrolCheckinFromMap)
        .toList(growable: false);
    final reports = listResults[2]
        .map(DtoMappers.incidentReportFromMap)
        .toList(growable: false);
    final sosEvents = listResults[3]
        .map(DtoMappers.sosEventFromMap)
        .toList(growable: false);
    final checkpoints = listResults[4]
        .map(DtoMappers.checkpointFromMap)
        .toList(growable: false);
    final emptyHouseWatches = listResults[5]
        .map(DtoMappers.emptyHouseWatchFromMap)
        .toList(growable: false);

    final roundConfig = _parseRoundConfig(siteConfigRow);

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
      year: period.year ?? startUtc.year,
      month: period.month ?? startUtc.month,
      schedules: schedules,
      checkins: checkins,
      reports: reports,
      sosEvents: sosEvents,
      officerNamesById: officerNamesById,
      periodRange: period,
      checkpoints: checkpoints,
      emptyHouseWatches: emptyHouseWatches,
      roundConfig: roundConfig,
      nowUtc: _clock().toUtc(),
    );

    return (summary: summary, checkins: checkins);
  }

  static PatrolRoundConfig _parseRoundConfig(Map<String, dynamic>? row) {
    if (row == null) {
      return const PatrolRoundConfig();
    }
    return PatrolRoundConfig(
      normalRoundMinutes: (row['normal_round_minutes'] as num?)?.toInt() ?? 120,
      peakNightStartHour: (row['peak_night_start_hour'] as num?)?.toInt() ?? 0,
      peakNightEndHour: (row['peak_night_end_hour'] as num?)?.toInt() ?? 5,
      peakRoundMinutes: (row['peak_round_minutes'] as num?)?.toInt() ?? 60,
    );
  }

  static CompliancePeriodRange _validateAndBuildMonthlyRange({
    required int year,
    required int month,
  }) {
    final bounds = _validateAndBuildPeriod(year: year, month: month);
    final mm = month.toString().padLeft(2, '0');
    return CompliancePeriodRange(
      startUtc: bounds.startUtc,
      endUtcExclusive: bounds.endUtcExclusive,
      label: '$year-$mm',
      preset: CompliancePeriodPreset.monthly,
      year: year,
      month: month,
    );
  }

  static void _validatePeriodRange(CompliancePeriodRange period) {
    if (!period.endUtcExclusive.toUtc().isAfter(period.startUtc.toUtc())) {
      throw const ValidationFailure(
        message: 'Rentang waktu laporan tidak valid (akhir harus setelah awal).',
        code: 'COMPLIANCE_INVALID_RANGE',
      );
    }
  }

  static CompliancePeriodRange _resolveRangeInput({
    CompliancePeriodRange? period,
    DateTime? startUtc,
    DateTime? endUtcExclusive,
    String? label,
  }) {
    if (period != null) {
      _validatePeriodRange(period);
      return period;
    }
    if (startUtc == null ||
        endUtcExclusive == null ||
        !endUtcExclusive.toUtc().isAfter(startUtc.toUtc())) {
      throw const ValidationFailure(
        message: 'Rentang waktu laporan wajib diisi dengan benar.',
        code: 'COMPLIANCE_INVALID_RANGE',
      );
    }
    final s = startUtc.toUtc();
    final e = endUtcExclusive.toUtc();
    return CompliancePeriodRange.custom(
      startUtc: s,
      endUtcExclusive: e,
      label: (label != null && label.trim().isNotEmpty)
          ? label.trim()
          : '${s.toIso8601String()} - ${e.toIso8601String()}',
    );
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
