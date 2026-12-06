import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';

void main() {
  const siteId = 'site-1';
  const wibOffset = Duration(hours: 7);

  DateTime wib(int year, int month, int day, int hour, [int minute = 0, int second = 0]) {
    return DateTime.utc(year, month, day, hour, minute, second).subtract(wibOffset);
  }

  Checkpoint buildCheckpoint(String id, String code, {bool isActive = true}) {
    return Checkpoint(
      id: id,
      siteId: siteId,
      code: code,
      name: 'Pos $code',
      description: '',
      latitude: -7.2575,
      longitude: 112.7521,
      radiusMeters: 30,
      sortOrder: 1,
      qrTokenVersion: 1,
      isActive: isActive,
      createdAt: DateTime.utc(2026, 1, 1),
    );
  }

  EmptyHouseWatch buildEmptyHouse({
    required String id,
    required EmptyHouseStatus status,
  }) {
    return EmptyHouseWatch(
      id: id,
      siteId: siteId,
      residentId: 'res-1',
      houseLabel: 'Blok C-08',
      latitude: -7.2576,
      longitude: 112.7522,
      startDate: DateTime.utc(2026, 6, 1),
      endDate: DateTime.utc(2026, 6, 5),
      emergencyContact: '081234567890',
      notes: '',
      status: status,
      createdAt: DateTime.utc(2026, 5, 30),
    );
  }

  PatrolCheckin buildCheckin({
    required String id,
    required String officerId,
    String checkpointId = '',
    String? emptyHouseWatchId,
    required DateTime capturedAtClient,
    DateTime? syncedAtServer,
    bool isOfflineSubmission = false,
    AutoVerificationStatus autoStatus = AutoVerificationStatus.autoVerified,
    ManualReviewStatus? manualStatus,
    List<CheckinFlagReason> flagReasons = const <CheckinFlagReason>[],
  }) {
    final effective = EffectiveCheckinStatus.resolve(
      autoStatus: autoStatus,
      manualStatus: manualStatus,
    );
    return PatrolCheckin(
      id: id,
      clientEventId: 'evt-$id',
      siteId: siteId,
      checkpointId: checkpointId,
      emptyHouseWatchId: emptyHouseWatchId,
      officerId: officerId,
      qrTokenVersionScanned: emptyHouseWatchId == null ? 1 : 0,
      photoPath: '$siteId/checkins/$officerId/$id.jpg',
      photoSha256: 'a' * 64,
      capturedAtClient: capturedAtClient,
      syncedAtServer: syncedAtServer ?? capturedAtClient,
      latitude: -7.2575,
      longitude: 112.7521,
      accuracyMeters: 8.0,
      distanceMeters: 4.0,
      isMocked: false,
      isOfflineSubmission: isOfflineSubmission,
      officerNote: '',
      autoStatus: autoStatus,
      flagReasons: flagReasons,
      manualStatus: manualStatus,
      effectiveStatus: effective,
      createdAt: syncedAtServer ?? capturedAtClient,
    );
  }

  group('PatrolRoundEngine window partitioning', () {
    test('builds 1h peak night buckets (00:00-04:59) with kentongan 1..4 and 2h normal buckets (05:00-23:59)', () {
      final windows = PatrolRoundEngine.buildDayWindows(
        localDate: DateTime.utc(2026, 6, 2),
      );

      final peakWindows = windows.where((w) => w.isPeakNight).toList();
      final normalWindows = windows.where((w) => !w.isPeakNight).toList();

      expect(peakWindows.length, 5);
      expect(
        peakWindows.map((w) => w.displayRangeLabel).toList(),
        equals([
          '00:00 - 00:59',
          '01:00 - 01:59',
          '02:00 - 02:59',
          '03:00 - 03:59',
          '04:00 - 04:59',
        ]),
      );
      expect(peakWindows.every((w) => w.durationMinutes == 60), isTrue);
      expect(peakWindows[0].kentonganIndex, isNull);
      expect(peakWindows[0].kentonganLabel, 'Tengah Malam');
      expect(peakWindows[1].kentonganIndex, 1);
      expect(peakWindows[1].kentonganLabel, 'Pukul Tiang 1x');
      expect(peakWindows[2].kentonganIndex, 2);
      expect(peakWindows[3].kentonganIndex, 3);
      expect(peakWindows[4].kentonganIndex, 4);
      expect(peakWindows[4].kentonganLabel, 'Pukul Tiang 4x');

      expect(normalWindows.length, 10);
      expect(normalWindows.first.displayRangeLabel, '05:00 - 06:59');
      expect(normalWindows.first.durationMinutes, 120);
      expect(normalWindows.first.kentonganIndex, isNull);
      expect(normalWindows[8].displayRangeLabel, '21:00 - 22:59');
      expect(normalWindows.last.displayRangeLabel, '23:00 - 23:59');
      expect(normalWindows.last.durationMinutes, 60);

      // Verify exact 24-hour contiguous coverage with zero gaps or overlaps.
      for (var i = 1; i < windows.length; i++) {
        expect(windows[i].startUtc, equals(windows[i - 1].endUtc));
      }
      expect(
        windows.last.endUtc.difference(windows.first.startUtc),
        const Duration(hours: 24),
      );
    });

    test('supports Site round config including midnight-wrapping peak night hours', () {
      final site = Site(
        id: siteId,
        name: 'Klaster Kenanga',
        siteType: SiteType.klaster,
        addressSummary: '',
        inviteCode: 'KNG20261',
        requireJoinApproval: true,
        centerLat: -7.25,
        centerLng: 112.75,
        defaultGeofenceMeters: 30,
        sosEscalationMinutes: 3,
        normalRoundMinutes: 120,
        peakNightStartHour: 23,
        peakNightEndHour: 5,
        peakRoundMinutes: 60,
        createdBy: 'admin-1',
        createdAt: DateTime.utc(2026, 1, 1),
      );

      final windows = PatrolRoundEngine.buildDayWindows(
        localDate: DateTime.utc(2026, 6, 2),
        config: PatrolRoundConfig.fromSite(site),
      );

      expect(windows.first.displayRangeLabel, '00:00 - 00:59');
      expect(windows.first.isPeakNight, isTrue);
      expect(windows.last.displayRangeLabel, '23:00 - 23:59');
      expect(windows.last.isPeakNight, isTrue);
      final normalWindows = windows.where((w) => !w.isPeakNight).toList();
      expect(normalWindows.length, 9);
      expect(normalWindows.every((w) => w.durationMinutes == 120), isTrue);
    });
  });

  group('PatrolRoundEngine collective progress, offline reconciliation, and non-backfill', () {
    test('aggregates crew progress across multiple officers and active approved empty houses only', () {
      final checkpoints = [
        buildCheckpoint('cp-1', 'POS-01'),
        buildCheckpoint('cp-2', 'POS-02'),
        buildCheckpoint('cp-inactive', 'POS-99', isActive: false),
      ];
      final watches = [
        buildEmptyHouse(id: 'eh-active', status: EmptyHouseStatus.active),
        buildEmptyHouse(
          id: 'eh-pending',
          status: EmptyHouseStatus.pendingApproval,
        ),
      ];
      final window = PatrolRoundEngine.resolveWindowForTimestamp(
        timestamp: wib(2026, 6, 2, 1, 15),
      );
      expect(window.displayRangeLabel, '01:00 - 01:59');

      final checkins = [
        buildCheckin(
          id: 'c-1',
          officerId: 'off-1',
          checkpointId: 'cp-1',
          capturedAtClient: wib(2026, 6, 2, 1, 10),
        ),
        buildCheckin(
          id: 'c-2',
          officerId: 'off-2',
          checkpointId: 'cp-2',
          capturedAtClient: wib(2026, 6, 2, 1, 22),
        ),
        buildCheckin(
          id: 'c-3',
          officerId: 'off-2',
          emptyHouseWatchId: 'eh-active',
          capturedAtClient: wib(2026, 6, 2, 1, 35),
        ),
      ];

      final evaluation = PatrolRoundEngine.evaluateWindow(
        window: window,
        checkpoints: checkpoints,
        emptyHouseWatches: watches,
        checkins: checkins,
        nowUtc: wib(2026, 6, 2, 1, 45),
      );

      expect(evaluation.totalTargetCount, 3);
      expect(evaluation.verifiedTargetCount, 3);
      expect(evaluation.missedTargetCount, 0);
      expect(evaluation.status, PatrolRoundStatus.completed);
      expect(evaluation.completionRate, 1.0);
    });

    test('reconciles offline 01:59 scan synced at 02:01 into 01:00-01:59 round and clears provisional missed state', () {
      final checkpoints = [
        buildCheckpoint('cp-1', 'POS-01'),
        buildCheckpoint('cp-2', 'POS-02'),
      ];
      final window01 = PatrolRoundEngine.resolveWindowForTimestamp(
        timestamp: wib(2026, 6, 2, 1, 0),
      );
      final onTimeCheckin = buildCheckin(
        id: 'c-1',
        officerId: 'off-1',
        checkpointId: 'cp-1',
        capturedAtClient: wib(2026, 6, 2, 1, 20),
      );

      // At 02:00:30 before offline sync arrives, 01:00-01:59 is provisionally missed.
      final beforeSync = PatrolRoundEngine.evaluateWindow(
        window: window01,
        checkpoints: checkpoints,
        checkins: [onTimeCheckin],
        nowUtc: wib(2026, 6, 2, 2, 0, 30),
      );
      expect(beforeSync.status, PatrolRoundStatus.missed);
      expect(beforeSync.verifiedTargetCount, 1);
      expect(beforeSync.missedCheckpointIds, equals({'cp-2'}));
      expect(beforeSync.wasReconciledFromOffline, isFalse);

      // Offline scan taken at 01:59:10 arrives on server at 02:01:05 and passes monotonic check.
      final offlineCheckin = buildCheckin(
        id: 'c-2-offline',
        officerId: 'off-2',
        checkpointId: 'cp-2',
        capturedAtClient: wib(2026, 6, 2, 1, 59, 10),
        syncedAtServer: wib(2026, 6, 2, 2, 1, 5),
        isOfflineSubmission: true,
        autoStatus: AutoVerificationStatus.autoVerified,
      );

      final afterSync = PatrolRoundEngine.evaluateWindow(
        window: window01,
        checkpoints: checkpoints,
        checkins: [onTimeCheckin, offlineCheckin],
        nowUtc: wib(2026, 6, 2, 2, 2),
      );

      expect(afterSync.status, PatrolRoundStatus.completed);
      expect(afterSync.verifiedTargetCount, 2);
      expect(afterSync.missedTargetCount, 0);
      expect(afterSync.wasReconciledFromOffline, isTrue);
      expect(afterSync.reconciledOfflineCheckinIds, equals(['c-2-offline']));

      final bucket = afterSync.toComplianceBucket();
      expect(bucket.isFullyVerified, isTrue);
      expect(bucket.reconciledOfflineCount, 1);
      expect(bucket.kentonganIndex, 1);
    });

    test('never backfills missed windows with late 02:05 scans or clock-tampered rejected scans', () {
      final checkpoints = [buildCheckpoint('cp-1', 'POS-01')];
      final lateCheckin = buildCheckin(
        id: 'c-late',
        officerId: 'off-1',
        checkpointId: 'cp-1',
        capturedAtClient: wib(2026, 6, 2, 2, 5),
      );
      final tamperedCheckin = buildCheckin(
        id: 'c-tamper',
        officerId: 'off-1',
        checkpointId: 'cp-1',
        capturedAtClient: wib(2026, 6, 2, 1, 50),
        syncedAtServer: wib(2026, 6, 2, 2, 10),
        autoStatus: AutoVerificationStatus.autoRejected,
        flagReasons: const [CheckinFlagReason.clockTamperDetected],
      );

      final evaluations = PatrolRoundEngine.evaluateRange(
        startUtc: wib(2026, 6, 2, 1, 0),
        endUtcExclusive: wib(2026, 6, 2, 3, 0),
        checkpoints: checkpoints,
        checkins: [lateCheckin, tamperedCheckin],
        nowUtc: wib(2026, 6, 2, 2, 15),
      );

      expect(evaluations.length, 2);
      expect(evaluations[0].window.displayRangeLabel, '01:00 - 01:59');
      expect(evaluations[0].status, PatrolRoundStatus.missed);
      expect(evaluations[0].verifiedTargetCount, 0);

      expect(evaluations[1].window.displayRangeLabel, '02:00 - 02:59');
      expect(evaluations[1].status, PatrolRoundStatus.completed);
      expect(evaluations[1].verifiedTargetCount, 1);
    });

    test('tracks verifiedCheckpointOfficerIds and verifiedEmptyHouseOfficerIds for self vs peer checks', () {
      final checkpoints = [
        buildCheckpoint('cp-1', 'POS-01'),
        buildCheckpoint('cp-2', 'POS-02'),
        buildCheckpoint('cp-3', 'POS-03'),
        buildCheckpoint('cp-4', 'POS-04'),
      ];
      final watches = [
        buildEmptyHouse(id: 'eh-1', status: EmptyHouseStatus.active),
        buildEmptyHouse(id: 'eh-2', status: EmptyHouseStatus.active),
      ];
      final window = PatrolRoundEngine.resolveWindowForTimestamp(
        timestamp: wib(2026, 6, 2, 1, 15),
      );

      final checkins = [
        // Self officer verifies cp-1.
        buildCheckin(
          id: 'c-self-cp1',
          officerId: 'off-1',
          checkpointId: 'cp-1',
          capturedAtClient: wib(2026, 6, 2, 1, 10),
        ),
        // Peer officer verifies cp-2 and eh-1.
        buildCheckin(
          id: 'c-peer-cp2',
          officerId: 'off-2',
          checkpointId: 'cp-2',
          capturedAtClient: wib(2026, 6, 2, 1, 12),
        ),
        buildCheckin(
          id: 'c-peer-eh1',
          officerId: 'off-2',
          emptyHouseWatchId: 'eh-1',
          capturedAtClient: wib(2026, 6, 2, 1, 14),
        ),
        // Both officers verify cp-3 (including one manual approval override).
        buildCheckin(
          id: 'c-both-1',
          officerId: 'off-1',
          checkpointId: 'cp-3',
          capturedAtClient: wib(2026, 6, 2, 1, 18),
        ),
        buildCheckin(
          id: 'c-both-2',
          officerId: 'off-2',
          checkpointId: 'cp-3',
          capturedAtClient: wib(2026, 6, 2, 1, 20),
          autoStatus: AutoVerificationStatus.flaggedReview,
          manualStatus: ManualReviewStatus.manualApproved,
        ),
        // Flagged and rejected check-ins must not attribute officers.
        buildCheckin(
          id: 'c-flagged-cp4',
          officerId: 'off-1',
          checkpointId: 'cp-4',
          capturedAtClient: wib(2026, 6, 2, 1, 22),
          autoStatus: AutoVerificationStatus.flaggedReview,
        ),
        buildCheckin(
          id: 'c-rejected-eh2',
          officerId: 'off-1',
          emptyHouseWatchId: 'eh-2',
          capturedAtClient: wib(2026, 6, 2, 1, 24),
          autoStatus: AutoVerificationStatus.autoRejected,
        ),
      ];

      final evaluation = PatrolRoundEngine.evaluateWindow(
        window: window,
        checkpoints: checkpoints,
        emptyHouseWatches: watches,
        checkins: checkins,
        nowUtc: wib(2026, 6, 2, 1, 45),
      );

      expect(evaluation.verifiedCheckpointOfficerIds['cp-1'], equals({'off-1'}));
      expect(evaluation.verifiedCheckpointOfficerIds['cp-2'], equals({'off-2'}));
      expect(
        evaluation.verifiedCheckpointOfficerIds['cp-3'],
        equals({'off-1', 'off-2'}),
      );
      expect(evaluation.verifiedCheckpointOfficerIds.containsKey('cp-4'), isFalse);
      expect(evaluation.verifiedEmptyHouseOfficerIds['eh-1'], equals({'off-2'}));
      expect(evaluation.verifiedEmptyHouseOfficerIds.containsKey('eh-2'), isFalse);

      expect(evaluation.isCheckpointVerifiedBy('cp-1', 'off-1'), isTrue);
      expect(evaluation.isCheckpointVerifiedBy('cp-1', 'off-2'), isFalse);
      expect(evaluation.isCheckpointVerifiedBy('cp-2', 'off-1'), isFalse);
      expect(evaluation.isCheckpointVerifiedBy('cp-2', 'off-2'), isTrue);
      expect(evaluation.isCheckpointVerifiedBy('cp-3', 'off-1'), isTrue);
      expect(evaluation.isCheckpointVerifiedBy('cp-3', 'off-2'), isTrue);
      expect(evaluation.isCheckpointVerifiedBy('cp-3', 'off-3'), isFalse);
      expect(evaluation.isCheckpointVerifiedBy('cp-1', null), isFalse);
      expect(evaluation.isCheckpointVerifiedBy('cp-1', '   '), isFalse);
      expect(evaluation.isCheckpointVerifiedBy('cp-4', 'off-1'), isFalse);

      expect(evaluation.isEmptyHouseVerifiedBy('eh-1', 'off-2'), isTrue);
      expect(evaluation.isEmptyHouseVerifiedBy('eh-1', 'off-1'), isFalse);
      expect(evaluation.isEmptyHouseVerifiedBy('eh-1', null), isFalse);
      expect(evaluation.isEmptyHouseVerifiedBy('eh-2', 'off-1'), isFalse);

      // Direct PatrolRoundEvaluation construction stays backward-compatible with default empty maps.
      final defaultEvaluation = PatrolRoundEvaluation(
        window: window,
        status: PatrolRoundStatus.inProgress,
        totalTargetCount: 1,
        verifiedCheckpointIds: const <String>{'cp-1'},
        flaggedCheckpointIds: const <String>{},
        missedCheckpointIds: const <String>{},
        verifiedEmptyHouseIds: const <String>{},
        flaggedEmptyHouseIds: const <String>{},
        missedEmptyHouseIds: const <String>{},
        reconciledOfflineCheckinIds: const <String>[],
      );
      expect(defaultEvaluation.verifiedCheckpointOfficerIds, isEmpty);
      expect(defaultEvaluation.verifiedEmptyHouseOfficerIds, isEmpty);
      expect(defaultEvaluation.isCheckpointVerifiedBy('cp-1', 'off-1'), isFalse);
      expect(defaultEvaluation.isEmptyHouseVerifiedBy('eh-1', 'off-1'), isFalse);
    });
  });
}
