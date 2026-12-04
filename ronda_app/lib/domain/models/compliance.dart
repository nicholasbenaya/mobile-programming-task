import 'dart:typed_data';

/// Period selector preset for monthly and on-demand compliance reports.
enum CompliancePeriodPreset {
  monthly('monthly'),
  today('today'),
  activeShift('active_shift'),
  custom('custom');

  const CompliancePeriodPreset(this.value);
  final String value;
}

/// Half-open UTC date-time window `[startUtc, endUtcExclusive)` for compliance analytics and export.
class CompliancePeriodRange {
  const CompliancePeriodRange({
    required this.startUtc,
    required this.endUtcExclusive,
    required this.label,
    this.preset = CompliancePeriodPreset.custom,
    this.year,
    this.month,
  });

  factory CompliancePeriodRange.monthly({
    required int year,
    required int month,
    Duration timezoneOffset = const Duration(hours: 7),
  }) {
    final startLocalAsUtc = DateTime.utc(year, month, 1);
    final endLocalAsUtc =
        month == 12 ? DateTime.utc(year + 1, 1, 1) : DateTime.utc(year, month + 1, 1);
    final mm = month.toString().padLeft(2, '0');
    return CompliancePeriodRange(
      startUtc: startLocalAsUtc.subtract(timezoneOffset),
      endUtcExclusive: endLocalAsUtc.subtract(timezoneOffset),
      label: '$year-$mm',
      preset: CompliancePeriodPreset.monthly,
      year: year,
      month: month,
    );
  }

  factory CompliancePeriodRange.today({
    required DateTime nowUtc,
    Duration timezoneOffset = const Duration(hours: 7),
  }) {
    final local = nowUtc.toUtc().add(timezoneOffset);
    final dayStartLocal = DateTime.utc(local.year, local.month, local.day);
    final dayEndLocal = dayStartLocal.add(const Duration(days: 1));
    final mm = local.month.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    return CompliancePeriodRange(
      startUtc: dayStartLocal.subtract(timezoneOffset),
      endUtcExclusive: dayEndLocal.subtract(timezoneOffset),
      label: 'Hari Ini (${local.year}-$mm-$dd)',
      preset: CompliancePeriodPreset.today,
      year: local.year,
      month: local.month,
    );
  }

  factory CompliancePeriodRange.custom({
    required DateTime startUtc,
    required DateTime endUtcExclusive,
    required String label,
    CompliancePeriodPreset preset = CompliancePeriodPreset.custom,
  }) {
    final start = startUtc.toUtc();
    final end = endUtcExclusive.toUtc();
    if (!end.isAfter(start)) {
      throw ArgumentError('endUtcExclusive harus setelah startUtc.');
    }
    return CompliancePeriodRange(
      startUtc: start,
      endUtcExclusive: end,
      label: label,
      preset: preset,
      year: start.year,
      month: start.month,
    );
  }

  final DateTime startUtc;
  final DateTime endUtcExclusive;
  final String label;
  final CompliancePeriodPreset preset;
  final int? year;
  final int? month;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompliancePeriodRange &&
          other.startUtc == startUtc &&
          other.endUtcExclusive == endUtcExclusive &&
          other.label == label &&
          other.preset == preset &&
          other.year == year &&
          other.month == month;

  @override
  int get hashCode =>
      Object.hash(startUtc, endUtcExclusive, label, preset, year, month);
}

/// Collective patrol round completion bucket rendered in V3 charts and exports.
class RoundComplianceBucket {
  const RoundComplianceBucket({
    required this.windowStartUtc,
    required this.windowEndUtc,
    required this.label,
    required this.isPeakNight,
    required this.totalTargetCount,
    required this.verifiedTargetCount,
    required this.missedTargetCount,
    this.kentonganIndex,
    this.reconciledOfflineCount = 0,
  });

  final DateTime windowStartUtc;
  final DateTime windowEndUtc;
  final String label;
  final bool isPeakNight;
  final int? kentonganIndex;
  final int totalTargetCount;
  final int verifiedTargetCount;
  final int missedTargetCount;
  final int reconciledOfflineCount;

  double? get completionRate {
    if (totalTargetCount == 0) {
      return null;
    }
    return verifiedTargetCount / totalTargetCount;
  }

  bool get isFullyVerified =>
      totalTargetCount > 0 && verifiedTargetCount >= totalTargetCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoundComplianceBucket &&
          other.windowStartUtc == windowStartUtc &&
          other.windowEndUtc == windowEndUtc &&
          other.label == label &&
          other.isPeakNight == isPeakNight &&
          other.kentonganIndex == kentonganIndex &&
          other.totalTargetCount == totalTargetCount &&
          other.verifiedTargetCount == verifiedTargetCount &&
          other.missedTargetCount == missedTargetCount &&
          other.reconciledOfflineCount == reconciledOfflineCount;

  @override
  int get hashCode => Object.hash(
        windowStartUtc,
        windowEndUtc,
        label,
        isPeakNight,
        kentonganIndex,
        totalTargetCount,
        verifiedTargetCount,
        missedTargetCount,
        reconciledOfflineCount,
      );
}

/// Aggregated compliance metrics computed strictly from real persisted site records.
class MonthlyComplianceSummary {
  const MonthlyComplianceSummary({
    required this.siteId,
    required this.year,
    required this.month,
    required this.totalScheduledShifts,
    required this.completedShifts,
    required this.totalCheckins,
    required this.verifiedCheckins,
    required this.flaggedCheckins,
    required this.rejectedCheckins,
    required this.manualApprovedOverrides,
    required this.manualRejectedOverrides,
    required this.openIncidentReports,
    required this.resolvedIncidentReports,
    required this.totalSosEvents,
    required this.officerStats,
    this.medianSosResponseSeconds,
    this.averageSosResponseSeconds,
    this.periodRange,
    this.roundBuckets = const <RoundComplianceBucket>[],
    this.totalRoundsEvaluated = 0,
    this.completedRounds = 0,
  });

  final String siteId;
  final int year;
  final int month;
  final int totalScheduledShifts;
  final int completedShifts;
  final int totalCheckins;
  final int verifiedCheckins;
  final int flaggedCheckins;
  final int rejectedCheckins;
  final int manualApprovedOverrides;
  final int manualRejectedOverrides;
  final int openIncidentReports;
  final int resolvedIncidentReports;
  final int totalSosEvents;
  final double? medianSosResponseSeconds;
  final double? averageSosResponseSeconds;
  final List<OfficerComplianceStat> officerStats;
  final CompliancePeriodRange? periodRange;
  final List<RoundComplianceBucket> roundBuckets;
  final int totalRoundsEvaluated;
  final int completedRounds;

  double? get shiftCompletionRate {
    if (totalScheduledShifts == 0) {
      return null;
    }
    return completedShifts / totalScheduledShifts;
  }

  double? get roundCompletionRate {
    if (totalRoundsEvaluated > 0) {
      return completedRounds / totalRoundsEvaluated;
    }
    if (roundBuckets.isEmpty) {
      return null;
    }
    final activeBuckets =
        roundBuckets.where((b) => b.totalTargetCount > 0).toList();
    if (activeBuckets.isEmpty) {
      return null;
    }
    final fullCount = activeBuckets.where((b) => b.isFullyVerified).length;
    return fullCount / activeBuckets.length;
  }

  int get pendingAuditCount => flaggedCheckins;
}

/// Per-officer monthly breakdown used in compliance dashboard and PDF exports.
class OfficerComplianceStat {
  const OfficerComplianceStat({
    required this.officerId,
    required this.officerName,
    required this.scheduledShifts,
    required this.verifiedCheckins,
    required this.flaggedCheckins,
    required this.rejectedCheckins,
  });

  final String officerId;
  final String officerName;
  final int scheduledShifts;
  final int verifiedCheckins;
  final int flaggedCheckins;
  final int rejectedCheckins;
}

/// In-memory exported CSV or PDF file ready to save or pass to OS share sheet.
class ExportFileResult {
  const ExportFileResult({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}
