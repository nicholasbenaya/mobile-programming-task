import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';

/// Lifecycle status of a collective patrol round window.
enum PatrolRoundStatus {
  upcoming('upcoming'),
  inProgress('in_progress'),
  completed('completed'),
  missed('missed');

  const PatrolRoundStatus(this.value);
  final String value;
}

/// Site-level cadence settings for 2h normal and 1h peak night rounds.
class PatrolRoundConfig {
  const PatrolRoundConfig({
    this.normalRoundMinutes = 120,
    this.peakNightStartHour = 0,
    this.peakNightEndHour = 5,
    this.peakRoundMinutes = 60,
    this.timezoneOffset = const Duration(hours: 7),
  });

  factory PatrolRoundConfig.fromSite(
    Site site, {
    Duration timezoneOffset = const Duration(hours: 7),
  }) {
    return PatrolRoundConfig(
      normalRoundMinutes: site.normalRoundMinutes,
      peakNightStartHour: site.peakNightStartHour,
      peakNightEndHour: site.peakNightEndHour,
      peakRoundMinutes: site.peakRoundMinutes,
      timezoneOffset: timezoneOffset,
    );
  }

  final int normalRoundMinutes;
  final int peakNightStartHour;
  final int peakNightEndHour;
  final int peakRoundMinutes;
  final Duration timezoneOffset;
}

/// Half-open `[startUtc, endUtc)` collective patrol round bucket.
class PatrolRoundWindow {
  const PatrolRoundWindow({
    required this.startUtc,
    required this.endUtc,
    required this.localDate,
    required this.displayRangeLabel,
    required this.shortLabel,
    required this.isPeakNight,
    required this.durationMinutes,
    this.kentonganIndex,
    this.kentonganLabel,
  });

  final DateTime startUtc;
  final DateTime endUtc;
  final DateTime localDate;
  final String displayRangeLabel;
  final String shortLabel;
  final bool isPeakNight;
  final int durationMinutes;
  final int? kentonganIndex;
  final String? kentonganLabel;

  bool containsUtc(DateTime timestamp) {
    final utc = timestamp.toUtc();
    return !utc.isBefore(startUtc) && utc.isBefore(endUtc);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PatrolRoundWindow &&
          other.startUtc == startUtc &&
          other.endUtc == endUtc &&
          other.localDate == localDate &&
          other.displayRangeLabel == displayRangeLabel &&
          other.shortLabel == shortLabel &&
          other.isPeakNight == isPeakNight &&
          other.durationMinutes == durationMinutes &&
          other.kentonganIndex == kentonganIndex &&
          other.kentonganLabel == kentonganLabel;

  @override
  int get hashCode => Object.hash(
        startUtc,
        endUtc,
        localDate,
        displayRangeLabel,
        shortLabel,
        isPeakNight,
        durationMinutes,
        kentonganIndex,
        kentonganLabel,
      );
}

/// Collective crew completion summary for a single [PatrolRoundWindow].
class PatrolRoundEvaluation {
  const PatrolRoundEvaluation({
    required this.window,
    required this.status,
    required this.totalTargetCount,
    required this.verifiedCheckpointIds,
    required this.flaggedCheckpointIds,
    required this.missedCheckpointIds,
    required this.verifiedEmptyHouseIds,
    required this.flaggedEmptyHouseIds,
    required this.missedEmptyHouseIds,
    required this.reconciledOfflineCheckinIds,
    this.verifiedCheckpointOfficerIds = const <String, Set<String>>{},
    this.verifiedEmptyHouseOfficerIds = const <String, Set<String>>{},
  });

  final PatrolRoundWindow window;
  final PatrolRoundStatus status;
  final int totalTargetCount;
  final Set<String> verifiedCheckpointIds;
  final Set<String> flaggedCheckpointIds;
  final Set<String> missedCheckpointIds;
  final Set<String> verifiedEmptyHouseIds;
  final Set<String> flaggedEmptyHouseIds;
  final Set<String> missedEmptyHouseIds;
  final List<String> reconciledOfflineCheckinIds;
  final Map<String, Set<String>> verifiedCheckpointOfficerIds;
  final Map<String, Set<String>> verifiedEmptyHouseOfficerIds;

  bool isCheckpointVerifiedBy(String checkpointId, String? userId) {
    final normalizedUserId = userId?.trim();
    if (normalizedUserId == null || normalizedUserId.isEmpty) {
      return false;
    }
    return verifiedCheckpointOfficerIds[checkpointId]?.contains(
          normalizedUserId,
        ) ??
        false;
  }

  bool isEmptyHouseVerifiedBy(String watchId, String? userId) {
    final normalizedUserId = userId?.trim();
    if (normalizedUserId == null || normalizedUserId.isEmpty) {
      return false;
    }
    return verifiedEmptyHouseOfficerIds[watchId]?.contains(normalizedUserId) ??
        false;
  }

  int get verifiedTargetCount =>
      verifiedCheckpointIds.length + verifiedEmptyHouseIds.length;

  int get flaggedTargetCount =>
      flaggedCheckpointIds.length + flaggedEmptyHouseIds.length;

  int get missedTargetCount =>
      missedCheckpointIds.length + missedEmptyHouseIds.length;

  bool get wasReconciledFromOffline => reconciledOfflineCheckinIds.isNotEmpty;

  double? get completionRate {
    if (totalTargetCount == 0) {
      return null;
    }
    return verifiedTargetCount / totalTargetCount;
  }

  RoundComplianceBucket toComplianceBucket() {
    return RoundComplianceBucket(
      windowStartUtc: window.startUtc,
      windowEndUtc: window.endUtc,
      label: window.displayRangeLabel,
      isPeakNight: window.isPeakNight,
      kentonganIndex: window.kentonganIndex,
      totalTargetCount: totalTargetCount,
      verifiedTargetCount: verifiedTargetCount,
      missedTargetCount: status == PatrolRoundStatus.missed
          ? missedTargetCount
          : 0,
      reconciledOfflineCount: reconciledOfflineCheckinIds.length,
    );
  }
}

/// Pure-Dart collective patrol round engine supporting 2h normal and 1h peak night
/// (`00:00-04:59`) windows, `capturedAtClient` bucket assignment, and offline reconciliation.
abstract final class PatrolRoundEngine {
  static const int _minutesPerDay = 24 * 60;

  /// Partitions a single local calendar day `[00:00, 24:00)` into contiguous round windows.
  static List<PatrolRoundWindow> buildDayWindows({
    required DateTime localDate,
    PatrolRoundConfig config = const PatrolRoundConfig(),
  }) {
    final normalizedDate = DateTime.utc(
      localDate.year,
      localDate.month,
      localDate.day,
    );
    final normalStep = config.normalRoundMinutes.clamp(30, 240);
    final peakStep = config.peakRoundMinutes.clamp(30, 120);
    final peakStartMin = config.peakNightStartHour.clamp(0, 23) * 60;
    final peakEndMin = config.peakNightEndHour.clamp(0, 23) * 60;

    final segments = <({int startMin, int endMin, bool isPeak})>[];
    if (peakStartMin == peakEndMin) {
      segments.add((startMin: 0, endMin: _minutesPerDay, isPeak: false));
    } else if (peakStartMin < peakEndMin) {
      if (peakStartMin > 0) {
        segments.add((startMin: 0, endMin: peakStartMin, isPeak: false));
      }
      segments.add((startMin: peakStartMin, endMin: peakEndMin, isPeak: true));
      if (peakEndMin < _minutesPerDay) {
        segments.add((
          startMin: peakEndMin,
          endMin: _minutesPerDay,
          isPeak: false,
        ));
      }
    } else {
      if (peakEndMin > 0) {
        segments.add((startMin: 0, endMin: peakEndMin, isPeak: true));
      }
      segments.add((startMin: peakEndMin, endMin: peakStartMin, isPeak: false));
      segments.add((
        startMin: peakStartMin,
        endMin: _minutesPerDay,
        isPeak: true,
      ));
    }

    final windows = <PatrolRoundWindow>[];
    for (final segment in segments) {
      final step = segment.isPeak ? peakStep : normalStep;
      var cursor = segment.startMin;
      while (cursor < segment.endMin) {
        final nextEnd = (cursor + step < segment.endMin)
            ? cursor + step
            : segment.endMin;
        final startLocal = normalizedDate.add(Duration(minutes: cursor));
        final endLocal = normalizedDate.add(Duration(minutes: nextEnd));
        final endInclusiveLocal = endLocal.subtract(const Duration(minutes: 1));
        final startHour = startLocal.hour;
        final kentonganIndex =
            (segment.isPeak && startHour >= 1 && startHour <= 4)
                ? startHour
                : null;
        final kentonganLabel = kentonganIndex != null
            ? 'Pukul Tiang ${kentonganIndex}x'
            : (segment.isPeak && startHour == 0 ? 'Tengah Malam' : null);

        windows.add(
          PatrolRoundWindow(
            startUtc: startLocal.subtract(config.timezoneOffset),
            endUtc: endLocal.subtract(config.timezoneOffset),
            localDate: normalizedDate,
            displayRangeLabel:
                '${_formatHhMm(startLocal)} - ${_formatHhMm(endInclusiveLocal)}',
            shortLabel: 'Ronde ${_formatHhMm(startLocal)}',
            isPeakNight: segment.isPeak,
            durationMinutes: nextEnd - cursor,
            kentonganIndex: kentonganIndex,
            kentonganLabel: kentonganLabel,
          ),
        );
        cursor = nextEnd;
      }
    }

    return List<PatrolRoundWindow>.unmodifiable(windows);
  }

  /// Resolves the unique [PatrolRoundWindow] containing [timestamp].
  static PatrolRoundWindow resolveWindowForTimestamp({
    required DateTime timestamp,
    PatrolRoundConfig config = const PatrolRoundConfig(),
  }) {
    final utc = timestamp.toUtc();
    final local = utc.add(config.timezoneOffset);
    final dayWindows = buildDayWindows(
      localDate: DateTime.utc(local.year, local.month, local.day),
      config: config,
    );
    return dayWindows.firstWhere(
      (window) => window.containsUtc(utc),
      orElse: () => dayWindows.last,
    );
  }

  /// Builds all round windows intersecting `[startUtc, endUtcExclusive)`.
  static List<PatrolRoundWindow> buildWindowsInRange({
    required DateTime startUtc,
    required DateTime endUtcExclusive,
    PatrolRoundConfig config = const PatrolRoundConfig(),
  }) {
    final rangeStart = startUtc.toUtc();
    final rangeEnd = endUtcExclusive.toUtc();
    if (!rangeEnd.isAfter(rangeStart)) {
      return const <PatrolRoundWindow>[];
    }

    final startLocal = rangeStart.add(config.timezoneOffset);
    final endLocal = rangeEnd
        .subtract(const Duration(milliseconds: 1))
        .add(config.timezoneOffset);

    var cursorDay = DateTime.utc(
      startLocal.year,
      startLocal.month,
      startLocal.day,
    );
    final lastDay = DateTime.utc(endLocal.year, endLocal.month, endLocal.day);

    final windows = <PatrolRoundWindow>[];
    while (!cursorDay.isAfter(lastDay)) {
      final dayWindows = buildDayWindows(localDate: cursorDay, config: config);
      for (final window in dayWindows) {
        if (window.endUtc.isAfter(rangeStart) &&
            window.startUtc.isBefore(rangeEnd)) {
          windows.add(window);
        }
      }
      cursorDay = cursorDay.add(const Duration(days: 1));
    }

    return List<PatrolRoundWindow>.unmodifiable(windows);
  }

  /// Evaluates collective crew progress for [window] strictly using `capturedAtClient`.
  /// Rejected check-ins never count and late captures cannot backfill earlier missed windows.
  static PatrolRoundEvaluation evaluateWindow({
    required PatrolRoundWindow window,
    required Iterable<Checkpoint> checkpoints,
    Iterable<EmptyHouseWatch> emptyHouseWatches = const <EmptyHouseWatch>[],
    required Iterable<PatrolCheckin> checkins,
    required DateTime nowUtc,
  }) {
    final activeCheckpointIds = <String>{
      for (final cp in checkpoints)
        if (cp.isActive) cp.id,
    };
    final activeEmptyHouseIds = <String>{
      for (final watch in emptyHouseWatches)
        if (watch.isActiveOnDate(window.localDate)) watch.id,
    };

    final verifiedCheckpointIds = <String>{};
    final flaggedCheckpointIds = <String>{};
    final verifiedEmptyHouseIds = <String>{};
    final flaggedEmptyHouseIds = <String>{};
    final verifiedCheckpointOfficerIds = <String, Set<String>>{};
    final verifiedEmptyHouseOfficerIds = <String, Set<String>>{};
    final reconciledOfflineIds = <String>[];

    for (final checkin in checkins) {
      if (!window.containsUtc(checkin.capturedAtClient)) {
        continue;
      }

      final syncedAfterClose = checkin.isOfflineSubmission &&
          !checkin.syncedAtServer.toUtc().isBefore(window.endUtc);

      if (checkin.isEmptyHouseCheckin) {
        final watchId = checkin.emptyHouseWatchId!;
        if (!activeEmptyHouseIds.contains(watchId)) {
          continue;
        }
        if (checkin.effectiveStatus.isApproved) {
          verifiedEmptyHouseIds.add(watchId);
          final officerId = checkin.officerId.trim();
          if (officerId.isNotEmpty) {
            verifiedEmptyHouseOfficerIds
                .putIfAbsent(watchId, () => <String>{})
                .add(officerId);
          }
          if (syncedAfterClose) {
            reconciledOfflineIds.add(checkin.id);
          }
        } else if (checkin.effectiveStatus.needsReview) {
          flaggedEmptyHouseIds.add(watchId);
        }
      } else if (checkin.checkpointId.isNotEmpty) {
        final checkpointId = checkin.checkpointId;
        if (!activeCheckpointIds.contains(checkpointId)) {
          continue;
        }
        if (checkin.effectiveStatus.isApproved) {
          verifiedCheckpointIds.add(checkpointId);
          final officerId = checkin.officerId.trim();
          if (officerId.isNotEmpty) {
            verifiedCheckpointOfficerIds
                .putIfAbsent(checkpointId, () => <String>{})
                .add(officerId);
          }
          if (syncedAfterClose) {
            reconciledOfflineIds.add(checkin.id);
          }
        } else if (checkin.effectiveStatus.needsReview) {
          flaggedCheckpointIds.add(checkpointId);
        }
      }
    }

    flaggedCheckpointIds.removeAll(verifiedCheckpointIds);
    flaggedEmptyHouseIds.removeAll(verifiedEmptyHouseIds);

    final missedCheckpointIds =
        activeCheckpointIds.difference(verifiedCheckpointIds);
    final missedEmptyHouseIds =
        activeEmptyHouseIds.difference(verifiedEmptyHouseIds);

    final totalTargets = activeCheckpointIds.length + activeEmptyHouseIds.length;
    final verifiedCount =
        verifiedCheckpointIds.length + verifiedEmptyHouseIds.length;
    final now = nowUtc.toUtc();

    final PatrolRoundStatus status;
    if (totalTargets > 0 && verifiedCount >= totalTargets) {
      status = PatrolRoundStatus.completed;
    } else if (now.isBefore(window.startUtc)) {
      status = PatrolRoundStatus.upcoming;
    } else if (now.isBefore(window.endUtc)) {
      status = PatrolRoundStatus.inProgress;
    } else {
      status = totalTargets == 0
          ? PatrolRoundStatus.completed
          : PatrolRoundStatus.missed;
    }

    return PatrolRoundEvaluation(
      window: window,
      status: status,
      totalTargetCount: totalTargets,
      verifiedCheckpointIds: Set<String>.unmodifiable(verifiedCheckpointIds),
      flaggedCheckpointIds: Set<String>.unmodifiable(flaggedCheckpointIds),
      missedCheckpointIds: Set<String>.unmodifiable(missedCheckpointIds),
      verifiedEmptyHouseIds: Set<String>.unmodifiable(verifiedEmptyHouseIds),
      flaggedEmptyHouseIds: Set<String>.unmodifiable(flaggedEmptyHouseIds),
      missedEmptyHouseIds: Set<String>.unmodifiable(missedEmptyHouseIds),
      reconciledOfflineCheckinIds: List<String>.unmodifiable(
        reconciledOfflineIds,
      ),
      verifiedCheckpointOfficerIds: Map<String, Set<String>>.unmodifiable({
        for (final entry in verifiedCheckpointOfficerIds.entries)
          entry.key: Set<String>.unmodifiable(entry.value),
      }),
      verifiedEmptyHouseOfficerIds: Map<String, Set<String>>.unmodifiable({
        for (final entry in verifiedEmptyHouseOfficerIds.entries)
          entry.key: Set<String>.unmodifiable(entry.value),
      }),
    );
  }

  /// Evaluates all collective rounds intersecting `[startUtc, endUtcExclusive)`.
  static List<PatrolRoundEvaluation> evaluateRange({
    required DateTime startUtc,
    required DateTime endUtcExclusive,
    required Iterable<Checkpoint> checkpoints,
    Iterable<EmptyHouseWatch> emptyHouseWatches = const <EmptyHouseWatch>[],
    required Iterable<PatrolCheckin> checkins,
    required DateTime nowUtc,
    PatrolRoundConfig config = const PatrolRoundConfig(),
  }) {
    final windows = buildWindowsInRange(
      startUtc: startUtc,
      endUtcExclusive: endUtcExclusive,
      config: config,
    );
    return windows
        .map(
          (window) => evaluateWindow(
            window: window,
            checkpoints: checkpoints,
            emptyHouseWatches: emptyHouseWatches,
            checkins: checkins,
            nowUtc: nowUtc,
          ),
        )
        .toList(growable: false);
  }

  static String _formatHhMm(DateTime localTime) {
    final hh = localTime.hour.toString().padLeft(2, '0');
    final mm = localTime.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}
