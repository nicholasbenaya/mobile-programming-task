import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/remote/dto_mappers.dart';
import 'package:ronda_app/data/repositories/supabase_schedule_repository.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:ronda_app/domain/services/auto_scheduler_service.dart';
import 'package:ronda_app/domain/services/shift_collision_rules.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeConnectivity implements ConnectivityMonitor {
  bool online = true;

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> watchOnlineChanges() => const Stream<bool>.empty();
}

class _InMemoryHandoverQueueStore implements OfflineQueueStore {
  final Map<String, QueuedHandoverRecord> handovers =
      <String, QueuedHandoverRecord>{};

  @override
  Future<void> enqueueHandover(QueuedHandoverRecord record) async {
    handovers[record.clientEventId] = record;
  }

  @override
  Future<List<QueuedHandoverRecord>> fetchPendingHandovers({
    String? siteId,
  }) async {
    return handovers.values
        .where((h) => siteId == null || h.siteId == siteId)
        .toList();
  }

  @override
  Future<void> deleteHandover(String clientEventId) async {
    handovers.remove(clientEventId);
  }

  @override
  Future<int> countPendingCheckins(String siteId) async => 0;

  @override
  Future<void> deleteCheckin(String clientEventId) async {}

  @override
  Future<void> deleteReport(String clientEventId) async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<void> enqueueCheckin(QueuedCheckinRecord record) async {}

  @override
  Future<void> enqueueReport(QueuedReportRecord record) async {}

  @override
  Future<QueuedCheckinRecord?> fetchCheckinById(String clientEventId) async =>
      null;

  @override
  Future<List<QueuedCheckinRecord>> fetchPendingCheckins({
    String? siteId,
    DateTime? dueBefore,
  }) async =>
      const <QueuedCheckinRecord>[];

  @override
  Future<List<QueuedReportRecord>> fetchPendingReports({String? siteId}) async =>
      const <QueuedReportRecord>[];

  @override
  Future<void> updateCheckinState({
    required String clientEventId,
    required OfflineSyncState syncState,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
  }) async {}

  @override
  Stream<int> watchPendingCheckinCount(String siteId) =>
      const Stream<int>.empty();
}

class _RecordingScheduleChannel extends Fake implements RealtimeChannel {
  _RecordingScheduleChannel(this.name);

  final String name;
  bool subscribed = false;
  bool removed = false;

  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload payload) callback,
  }) =>
      this;

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus status, Object? error)? callback,
    Duration? timeout,
  ]) {
    subscribed = true;
    return this;
  }
}

class _RecordingScheduleSupabaseClient extends Fake implements SupabaseClient {
  final List<_RecordingScheduleChannel> createdChannels =
      <_RecordingScheduleChannel>[];
  final List<String> removedChannelNames = <String>[];

  @override
  RealtimeChannel channel(
    String name, {
    RealtimeChannelConfig opts = const RealtimeChannelConfig(),
  }) {
    final channel = _RecordingScheduleChannel(name);
    createdChannels.add(channel);
    return channel;
  }

  @override
  Future<String> removeChannel(RealtimeChannel channel) async {
    if (channel is _RecordingScheduleChannel) {
      channel.removed = true;
      removedChannelNames.add(channel.name);
    }
    return 'ok';
  }
}

class _FakeScheduleRemoteDataSource implements ScheduleRemoteDataSource {
  String? userId = 'officer-a';
  Object? nextError;

  final List<Map<String, dynamic>> storedTemplates = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> storedSchedules = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> storedSwaps = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> storedHandovers = <Map<String, dynamic>>[];
  final List<String> uploadedHandoverPhotos = <String>[];
  final List<String> deletedTemplateIds = <String>[];
  final List<String> deactivatedTemplateIds = <String>[];
  Object? nextDeleteTemplateError;

  Map<String, dynamic>? lastSwapUpdate;
  String? lastAcceptedSwapId;
  Map<String, dynamic>? lastHandoverAckUpdate;

  void _throwIfConfigured() {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
  }

  @override
  String? get currentUserId => userId;

  @override
  Stream<List<Map<String, dynamic>>> watchShiftTemplateRows(String siteId) =>
      Stream<List<Map<String, dynamic>>>.value(
        storedTemplates
            .where((t) => t['site_id'] == siteId)
            .toList(growable: false),
      );

  @override
  Future<List<Map<String, dynamic>>> fetchShiftTemplateRows(
    String siteId,
  ) async {
    _throwIfConfigured();
    return storedTemplates
        .where((t) => t['site_id'] == siteId)
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>> upsertShiftTemplateRow({
    String? templateId,
    required Map<String, dynamic> payload,
  }) async {
    _throwIfConfigured();
    if (templateId != null && templateId.isNotEmpty) {
      final idx = storedTemplates.indexWhere((t) => t['id'] == templateId);
      final updated = <String, dynamic>{
        'id': templateId,
        ...payload,
      };
      if (idx >= 0) {
        storedTemplates[idx] = updated;
      } else {
        storedTemplates.add(updated);
      }
      return updated;
    }
    final created = <String, dynamic>{
      'id': 'tpl-${storedTemplates.length + 1}',
      ...payload,
    };
    storedTemplates.add(created);
    return created;
  }

  @override
  Future<bool> hasSchedulesForTemplate(String templateId) async {
    _throwIfConfigured();
    return storedSchedules.any((s) => s['template_id'] == templateId);
  }

  @override
  Future<void> deleteShiftTemplateRow(String templateId) async {
    _throwIfConfigured();
    final err = nextDeleteTemplateError;
    if (err != null) {
      nextDeleteTemplateError = null;
      throw err;
    }
    deletedTemplateIds.add(templateId);
    storedTemplates.removeWhere((t) => t['id'] == templateId);
  }

  @override
  Future<void> deactivateShiftTemplateRow(String templateId) async {
    _throwIfConfigured();
    deactivatedTemplateIds.add(templateId);
    for (var i = 0; i < storedTemplates.length; i++) {
      if (storedTemplates[i]['id'] == templateId) {
        storedTemplates[i] = <String, dynamic>{
          ...storedTemplates[i],
          'is_active': false,
        };
      }
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> watchScheduleRows({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) =>
      const Stream<List<Map<String, dynamic>>>.empty();

  @override
  Future<List<Map<String, dynamic>>> fetchScheduleRows({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    _throwIfConfigured();
    return storedSchedules
        .where((s) => s['site_id'] == siteId)
        .toList(growable: false);
  }

  @override
  Future<List<Map<String, dynamic>>> insertScheduleRows(
    List<Map<String, dynamic>> rows,
  ) async {
    _throwIfConfigured();
    final inserted = <Map<String, dynamic>>[];
    for (var i = 0; i < rows.length; i++) {
      final row = <String, dynamic>{
        'id': 'sched-auto-$i',
        ...rows[i],
        'created_at': '2026-06-01T00:00:00Z',
      };
      storedSchedules.add(row);
      inserted.add(row);
    }
    return inserted;
  }

  @override
  Future<Map<String, dynamic>> insertScheduleRow(
    Map<String, dynamic> row,
  ) async {
    _throwIfConfigured();
    final created = <String, dynamic>{
      'id': 'sched-${storedSchedules.length + 1}',
      ...row,
      'created_at': '2026-06-01T00:00:00Z',
    };
    storedSchedules.add(created);
    return created;
  }

  @override
  Future<void> updateScheduleStatusRow({
    required String scheduleId,
    required String status,
  }) async {
    _throwIfConfigured();
  }

  @override
  Future<void> deleteScheduleRow(String scheduleId) async {
    _throwIfConfigured();
    storedSchedules.removeWhere((s) => s['id'] == scheduleId);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchShiftSwapRows(String siteId) =>
      Stream<List<Map<String, dynamic>>>.value(storedSwaps);

  @override
  Future<List<Map<String, dynamic>>> fetchPendingSwapRowsForSchedule(
    String scheduleId,
  ) async {
    _throwIfConfigured();
    return storedSwaps
        .where((s) => s['schedule_id'] == scheduleId && s['status'] == 'pending')
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>?> fetchScheduleRowById(String scheduleId) async {
    _throwIfConfigured();
    for (final row in storedSchedules) {
      if (row['id'] == scheduleId) {
        return row;
      }
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> insertShiftSwapRow(
    Map<String, dynamic> payload,
  ) async {
    _throwIfConfigured();
    final created = <String, dynamic>{
      'id': 'swap-${storedSwaps.length + 1}',
      ...payload,
      'created_at': '2026-06-09T00:00:00Z',
    };
    storedSwaps.add(created);
    return created;
  }

  @override
  Future<Map<String, dynamic>> rpcAcceptShiftSwap(String swapId) async {
    _throwIfConfigured();
    lastAcceptedSwapId = swapId;
    return <String, dynamic>{
      'id': swapId,
      'site_id': 'site-1',
      'schedule_id': 'sched-1',
      'requester_id': 'officer-a',
      'target_officer_id': 'officer-b',
      'reason': 'Keperluan keluarga',
      'status': 'accepted',
      'expires_at': '2026-06-10T12:00:00Z',
      'responded_at': '2026-06-09T10:00:00Z',
      'created_at': '2026-06-09T08:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>> updateShiftSwapRow({
    required String swapId,
    required Map<String, dynamic> updates,
  }) async {
    _throwIfConfigured();
    lastSwapUpdate = updates;
    return <String, dynamic>{
      'id': swapId,
      'site_id': 'site-1',
      'schedule_id': 'sched-1',
      'requester_id': 'officer-a',
      'target_officer_id': 'officer-b',
      'reason': 'Keperluan keluarga',
      'status': updates['status'],
      'expires_at': '2026-06-10T12:00:00Z',
      'responded_at': updates['responded_at'],
      'created_at': '2026-06-09T08:00:00Z',
    };
  }

  @override
  Stream<List<Map<String, dynamic>>> watchHandoverRows(String siteId) =>
      const Stream<List<Map<String, dynamic>>>.empty();

  @override
  Future<void> uploadHandoverPhoto({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    _throwIfConfigured();
    uploadedHandoverPhotos.add(storagePath);
  }

  @override
  Future<Map<String, dynamic>> insertHandoverRow(
    Map<String, dynamic> payload,
  ) async {
    _throwIfConfigured();
    final created = <String, dynamic>{
      'id': 'ho-${storedHandovers.length + 1}',
      ...payload,
      'created_at': '2026-06-10T00:00:00Z',
    };
    storedHandovers.add(created);
    return created;
  }

  @override
  Future<Map<String, dynamic>> updateHandoverRow({
    required String handoverId,
    required Map<String, dynamic> updates,
  }) async {
    _throwIfConfigured();
    lastHandoverAckUpdate = updates;
    return <String, dynamic>{
      'id': handoverId,
      'site_id': 'site-1',
      'author_id': 'officer-a',
      'summary': 'Gerbang utara terkunci',
      'asset_status': 'Senter dan kunci lengkap',
      'acknowledged_by': updates['acknowledged_by'],
      'acknowledged_at': updates['acknowledged_at'],
      'created_at': '2026-06-10T00:00:00Z',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{'id': 'officer-a', 'full_name': 'Petugas A'},
      <String, dynamic>{'id': 'officer-b', 'full_name': 'Petugas B'},
    ];
  }
}

void main() {
  group('AutoSchedulerService', () {
    const morning = ShiftTemplate(
      id: 'tpl-pagi',
      siteId: 'site-1',
      name: 'Shift Pagi',
      startTime: '06:00',
      endTime: '14:00',
      isOvernight: false,
      isActive: true,
    );
    const night = ShiftTemplate(
      id: 'tpl-malam',
      siteId: 'site-1',
      name: 'Shift Malam',
      startTime: '22:00',
      endTime: '06:00',
      isOvernight: true,
      isActive: true,
    );

    test('rotates officers fairly across a 6-day cycle with zero overlaps', () {
      final drafts = AutoSchedulerService.generate(
        siteId: 'site-1',
        config: AutoScheduleConfig(
          startDate: DateTime.utc(2026, 6, 1),
          endDate: DateTime.utc(2026, 6, 6),
          officerIds: const ['off-1', 'off-2', 'off-3'],
          templates: const [morning, night],
          workDaysPerCycle: 5,
          restDaysPerCycle: 1,
          officersPerShift: 1,
        ),
      );

      // 6 days * 2 shifts/day = 12 shifts distributed evenly across 3 officers.
      expect(drafts, hasLength(12));

      final counts = <String, int>{};
      for (final d in drafts) {
        counts[d.officerId] = (counts[d.officerId] ?? 0) + 1;
      }
      expect(counts['off-1'], 4);
      expect(counts['off-2'], 4);
      expect(counts['off-3'], 4);

      // Verify zero overlapping windows for every officer.
      for (var i = 0; i < drafts.length; i++) {
        for (var j = i + 1; j < drafts.length; j++) {
          if (drafts[i].officerId == drafts[j].officerId) {
            expect(
              ShiftCollisionRules.intervalsOverlap(
                startA: drafts[i].startsAt,
                endA: drafts[i].endsAt,
                startB: drafts[j].startsAt,
                endB: drafts[j].endsAt,
              ),
              isFalse,
            );
          }
        }
      }
    });

    test('avoids colliding with pre-existing schedules', () {
      final preExisting = PatrolSchedule(
        id: 'existing-1',
        siteId: 'site-1',
        officerId: 'off-1',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 6, 1),
        startsAt: DateTime.utc(2026, 6, 1, 15, 0), // 22:00 WIB
        endsAt: DateTime.utc(2026, 6, 1, 23, 0), // 06:00 WIB next day
        status: ScheduleStatus.scheduled,
        createdAt: DateTime.utc(2026, 5, 20),
      );

      final drafts = AutoSchedulerService.generate(
        siteId: 'site-1',
        config: AutoScheduleConfig(
          startDate: DateTime.utc(2026, 6, 1),
          endDate: DateTime.utc(2026, 6, 1),
          officerIds: const ['off-1', 'off-2'],
          templates: const [night],
        ),
        existingSchedules: [preExisting],
      );

      expect(drafts, hasLength(1));
      expect(drafts.single.officerId, 'off-2');
    });

    test('throws ValidationFailure for invalid config inputs', () {
      expect(
        () => AutoSchedulerService.generate(
          siteId: 'site-1',
          config: AutoScheduleConfig(
            startDate: DateTime.utc(2026, 6, 5),
            endDate: DateTime.utc(2026, 6, 1),
            officerIds: const ['off-1'],
            templates: const [night],
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('SupabaseScheduleRepository', () {
    late _FakeScheduleRemoteDataSource remote;
    late _InMemoryHandoverQueueStore queueStore;
    late _FakeConnectivity connectivity;
    late DateTime currentNow;
    late List<String> deletedPhotos;
    late SupabaseScheduleRepository repo;

    setUp(() {
      remote = _FakeScheduleRemoteDataSource();
      queueStore = _InMemoryHandoverQueueStore();
      connectivity = _FakeConnectivity();
      currentNow = DateTime.utc(2026, 6, 10, 10, 0);
      deletedPhotos = <String>[];

      repo = SupabaseScheduleRepository.withDataSource(
        remoteDataSource: remote,
        queueStore: queueStore,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([7, 8, 9]),
        photoDeleter: (path) async => deletedPhotos.add(path),
        clock: () => currentNow,
      );
    });

    test('assignManualShift rejects overlapping shifts for the same officer', () async {
      final first = await repo.assignManualShift(
        siteId: 'site-1',
        officerId: 'officer-a',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 6, 10),
        startsAt: DateTime.utc(2026, 6, 10, 15, 0),
        endsAt: DateTime.utc(2026, 6, 10, 23, 0),
      );
      expect(first.officerId, 'officer-a');

      await expectLater(
        repo.assignManualShift(
          siteId: 'site-1',
          officerId: 'officer-a',
          shiftName: 'Shift Tambahan',
          shiftDate: DateTime.utc(2026, 6, 10),
          startsAt: DateTime.utc(2026, 6, 10, 20, 0),
          endsAt: DateTime.utc(2026, 6, 11, 2, 0),
        ),
        throwsA(isA<ConflictFailure>()),
      );
    });

    test('requestShiftSwap enforces 3-hour expiry and single-pending constraint, respondShiftSwap calls RPC', () async {
      final sched = await repo.assignManualShift(
        siteId: 'site-1',
        officerId: 'officer-a',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 6, 10),
        startsAt: DateTime.utc(2026, 6, 10, 15, 0),
        endsAt: DateTime.utc(2026, 6, 10, 23, 0),
      );

      // Valid request 5 hours before shift start.
      final swap = await repo.requestShiftSwap(
        siteId: 'site-1',
        scheduleId: sched.id,
        targetOfficerId: 'officer-b',
        reason: 'Ada urusan keluarga',
      );
      expect(swap.status, SwapStatus.pending);
      expect(swap.expiresAt, DateTime.utc(2026, 6, 10, 12, 0));

      // Second pending swap for the same shift is rejected.
      await expectLater(
        repo.requestShiftSwap(
          siteId: 'site-1',
          scheduleId: sched.id,
          targetOfficerId: 'officer-c',
          reason: 'Cadangan',
        ),
        throwsA(isA<ConflictFailure>()),
      );

      // Clear pending swaps and move clock past the 3-hour deadline.
      remote.storedSwaps.clear();
      currentNow = DateTime.utc(2026, 6, 10, 12, 30);
      await expectLater(
        repo.requestShiftSwap(
          siteId: 'site-1',
          scheduleId: sched.id,
          targetOfficerId: 'officer-b',
          reason: 'Terlambat mengajukan',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Accept calls atomic accept_shift_swap RPC; reject updates status directly.
      final accepted = await repo.respondShiftSwap(swapId: swap.id, accept: true);
      expect(remote.lastAcceptedSwapId, swap.id);
      expect(accepted.status, SwapStatus.accepted);

      final rejected = await repo.respondShiftSwap(swapId: swap.id, accept: false);
      expect(remote.lastSwapUpdate?['status'], 'rejected');
      expect(rejected.status, SwapStatus.rejected);

      // Server expired error maps to ConflictFailure.
      remote.nextError = const PostgrestException(
        message: 'Permintaan tukar shift sudah kedaluwarsa.',
        code: '23505',
      );
      await expectLater(
        repo.respondShiftSwap(swapId: swap.id, accept: true),
        throwsA(isA<ConflictFailure>()),
      );
    });

    test('watchShiftSwaps marks overdue pending swaps as expired', () async {
      remote.storedSwaps.add(<String, dynamic>{
        'id': 'swap-overdue',
        'site_id': 'site-1',
        'schedule_id': 'sched-1',
        'requester_id': 'officer-a',
        'target_officer_id': 'officer-b',
        'reason': 'Sakit',
        'status': 'pending',
        'expires_at': '2026-06-10T09:00:00Z',
        'created_at': '2026-06-09T09:00:00Z',
      });

      final swaps = await repo.watchShiftSwaps('site-1').first;
      expect(swaps.single.status, SwapStatus.expired);
      expect(swaps.single.requesterName, 'Petugas A');
    });

    test('submitHandover supports offline queueing, flush, photo cleanup, and acknowledgeHandover', () async {
      connectivity.online = false;
      final offlineDraft = await repo.submitHandover(
        siteId: 'site-1',
        summary: 'Semua gerbang terkunci rapi',
        assetStatus: 'Kunci pos dan HT lengkap',
        localPhotoPath: '/local/handover.jpg',
        clientEventId: 'ho-evt-1',
      );
      expect(offlineDraft.clientEventId, 'ho-evt-1');
      expect(queueStore.handovers.containsKey('ho-evt-1'), isTrue);
      expect(deletedPhotos, isEmpty);

      connectivity.online = true;
      final flushed = await repo.flushOfflineHandovers(siteId: 'site-1');
      expect(flushed, 1);
      expect(queueStore.handovers, isEmpty);
      expect(
        remote.uploadedHandoverPhotos,
        ['site-1/handovers/officer-a/ho-evt-1.jpg'],
      );
      expect(deletedPhotos, ['/local/handover.jpg']);

      // Network failure during online submit falls back cleanly to SQLite queue.
      remote.nextError = const SocketException('Timeout');
      await repo.submitHandover(
        siteId: 'site-1',
        summary: 'Catatan shift malam',
        clientEventId: 'ho-evt-2',
      );
      expect(queueStore.handovers.containsKey('ho-evt-2'), isTrue);

      // Acknowledge handover sets acknowledged_by & acknowledged_at.
      remote.userId = 'officer-b';
      final acked = await repo.acknowledgeHandover('ho-1');
      expect(acked.isAcknowledged, isTrue);
      expect(acked.acknowledgedBy, 'officer-b');
      expect(remote.lastHandoverAckUpdate?['acknowledged_by'], 'officer-b');
    });

    test('generateAutoSchedule supports 2-3 officersPerShift without collisions and tops up partially filled shifts', () async {
      const pagi = ShiftTemplate(
        id: 'tpl-pagi',
        siteId: 'site-1',
        name: 'Shift Pagi',
        startTime: '06:00',
        endTime: '14:00',
        isOvernight: false,
        isActive: true,
      );
      const sore = ShiftTemplate(
        id: 'tpl-sore',
        siteId: 'site-1',
        name: 'Shift Sore',
        startTime: '14:00',
        endTime: '22:00',
        isOvernight: false,
        isActive: true,
      );
      const malam = ShiftTemplate(
        id: 'tpl-malam',
        siteId: 'site-1',
        name: 'Shift Malam',
        startTime: '22:00',
        endTime: '06:00',
        isOvernight: true,
        isActive: true,
      );

      // 3 x 8h continuous shifts with 3 officers per shift across 9 officers for 2 days.
      final generated = await repo.generateAutoSchedule(
        siteId: 'site-1',
        config: AutoScheduleConfig(
          startDate: DateTime.utc(2026, 6, 15),
          endDate: DateTime.utc(2026, 6, 16),
          officerIds: const [
            'off-1',
            'off-2',
            'off-3',
            'off-4',
            'off-5',
            'off-6',
            'off-7',
            'off-8',
            'off-9',
          ],
          templates: const [pagi, sore, malam],
          workDaysPerCycle: 5,
          restDaysPerCycle: 1,
          officersPerShift: 3,
        ),
      );

      // 2 days * 3 shifts * 3 officers/shift = 18 shifts with zero overlaps.
      expect(generated, hasLength(18));

      final byWindow = <String, Set<String>>{};
      for (final s in generated) {
        final key = '${s.templateId}|${s.startsAt.toIso8601String()}';
        byWindow.putIfAbsent(key, () => <String>{}).add(s.officerId);
      }
      expect(byWindow.length, 6);
      for (final crew in byWindow.values) {
        expect(crew.length, 3);
      }

      for (var i = 0; i < generated.length; i++) {
        for (var j = i + 1; j < generated.length; j++) {
          if (generated[i].officerId == generated[j].officerId) {
            expect(
              ShiftCollisionRules.intervalsOverlap(
                startA: generated[i].startsAt,
                endA: generated[i].endsAt,
                startB: generated[j].startsAt,
                endB: generated[j].endsAt,
              ),
              isFalse,
            );
          }
        }
      }

      // Re-running with 1 officer already assigned on a 2-officer shift tops up by exactly 1.
      remote.storedSchedules.clear();
      await repo.assignManualShift(
        siteId: 'site-1',
        officerId: 'officer-a',
        templateId: 'tpl-malam',
        shiftName: 'Shift Malam',
        shiftDate: DateTime.utc(2026, 6, 20),
        startsAt: DateTime.utc(2026, 6, 20, 15, 0),
        endsAt: DateTime.utc(2026, 6, 20, 23, 0),
      );

      final toppedUp = await repo.generateAutoSchedule(
        siteId: 'site-1',
        config: AutoScheduleConfig(
          startDate: DateTime.utc(2026, 6, 20),
          endDate: DateTime.utc(2026, 6, 20),
          officerIds: const ['officer-a', 'officer-b', 'officer-c'],
          templates: const [malam],
          workDaysPerCycle: 5,
          restDaysPerCycle: 1,
          officersPerShift: 2,
        ),
      );

      expect(toppedUp, hasLength(1));
      expect(toppedUp.single.officerId, isNot('officer-a'));
      expect(remote.storedSchedules, hasLength(2));
    });

    test('normalizes shift template HH:mm and deduplicates active templates by name or window', () async {
      final mapped = DtoMappers.shiftTemplateFromMap(<String, dynamic>{
        'id': 'tpl-malam',
        'site_id': 'site-1',
        'name': 'Shift Malam',
        'start_time': '22:00:00',
        'end_time': '06:00:00',
        'is_overnight': true,
        'is_active': true,
      });
      expect(mapped.startTime, '22:00');
      expect(mapped.endTime, '06:00');
      expect(mapped.timeRangeLabel, '22:00 - 06:00');

      remote.storedTemplates.add(<String, dynamic>{
        'id': 'tpl-existing',
        'site_id': 'site-1',
        'name': 'Shift Malam',
        'start_time': '22:00:00',
        'end_time': '06:00:00',
        'is_overnight': true,
        'is_active': true,
      });

      // Deduplicates case-insensitive name match without inserting a second row.
      final byName = await repo.saveShiftTemplate(
        siteId: 'site-1',
        name: 'shift malam',
        startTime: '22:00:00',
        endTime: '06:00:00',
        isOvernight: true,
      );
      expect(byName.id, 'tpl-existing');
      expect(byName.startTime, '22:00');
      expect(byName.endTime, '06:00');
      expect(remote.storedTemplates, hasLength(1));

      // Deduplicates matching normalized (startTime, endTime, isOvernight) window.
      final byWindow = await repo.saveShiftTemplate(
        siteId: 'site-1',
        name: 'Regu Malam',
        startTime: '22:00',
        endTime: '06:00',
        isOvernight: true,
      );
      expect(byWindow.id, 'tpl-existing');
      expect(remote.storedTemplates, hasLength(1));

      // Inserts a new template when neither name nor window matches any active row.
      final morning = await repo.saveShiftTemplate(
        siteId: 'site-1',
        name: 'Shift Pagi',
        startTime: '06:00:00',
        endTime: '14:00:00',
        isOvernight: false,
      );
      expect(morning.id, isNot('tpl-existing'));
      expect(morning.timeRangeLabel, '06:00 - 14:00');
      expect(remote.storedTemplates, hasLength(2));
    });

    test('deactivateShiftTemplate deletes unreferenced templates and soft-deactivates referenced or locked ones', () async {
      remote.storedTemplates.addAll(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'tpl-unused',
          'site_id': 'site-1',
          'name': 'Regu Malam',
          'start_time': '08:00:00',
          'end_time': '12:00:00',
          'is_overnight': false,
          'is_active': true,
        },
        <String, dynamic>{
          'id': 'tpl-referenced',
          'site_id': 'site-1',
          'name': 'Regu Malam',
          'start_time': '08:00:00',
          'end_time': '12:00:00',
          'is_overnight': false,
          'is_active': true,
        },
        <String, dynamic>{
          'id': 'tpl-fallback',
          'site_id': 'site-1',
          'name': 'Regu Sore',
          'start_time': '14:00:00',
          'end_time': '22:00:00',
          'is_overnight': false,
          'is_active': true,
        },
      ]);
      remote.storedSchedules.add(<String, dynamic>{
        'id': 'sched-ref-1',
        'site_id': 'site-1',
        'officer_id': 'officer-a',
        'template_id': 'tpl-referenced',
        'shift_name': 'Regu Malam',
        'shift_date': '2026-06-10',
        'starts_at': '2026-06-10T01:00:00Z',
        'ends_at': '2026-06-10T05:00:00Z',
        'status': 'scheduled',
        'created_at': '2026-06-01T00:00:00Z',
      });

      await repo.deactivateShiftTemplate('tpl-unused');
      expect(remote.deletedTemplateIds, ['tpl-unused']);
      expect(remote.storedTemplates.any((t) => t['id'] == 'tpl-unused'), isFalse);

      await repo.deactivateShiftTemplate('tpl-referenced');
      expect(remote.deactivatedTemplateIds, contains('tpl-referenced'));
      final deactivatedRow = remote.storedTemplates
          .firstWhere((t) => t['id'] == 'tpl-referenced');
      expect(deactivatedRow['is_active'], isFalse);

      remote.nextDeleteTemplateError = const PostgrestException(
        message: 'Foreign key violation',
        code: '23503',
      );
      await repo.deactivateShiftTemplate('tpl-fallback');
      expect(remote.deactivatedTemplateIds, contains('tpl-fallback'));
      final fallbackRow = remote.storedTemplates
          .firstWhere((t) => t['id'] == 'tpl-fallback');
      expect(fallbackRow['is_active'], isFalse);
    });

    test('maps PatrolSchedule.updatedAt in DTO, copyWith, equality, and hashCode', () {
      final mappedWithUpdatedAt = DtoMappers.patrolScheduleFromMap(<String, dynamic>{
        'id': 'sched-upd-1',
        'site_id': 'site-1',
        'officer_id': 'officer-a',
        'shift_name': 'Shift Malam',
        'shift_date': '2026-06-10',
        'starts_at': '2026-06-10T15:00:00Z',
        'ends_at': '2026-06-10T23:00:00Z',
        'status': 'completed',
        'created_at': '2026-06-09T08:00:00Z',
        'updated_at': '2026-06-10T22:15:00Z',
      });
      expect(
        mappedWithUpdatedAt.updatedAt,
        DateTime.utc(2026, 6, 10, 22, 15),
      );

      final mappedWithoutUpdatedAt = DtoMappers.patrolScheduleFromMap(<String, dynamic>{
        'id': 'sched-upd-1',
        'site_id': 'site-1',
        'officer_id': 'officer-a',
        'shift_name': 'Shift Malam',
        'shift_date': '2026-06-10',
        'starts_at': '2026-06-10T15:00:00Z',
        'ends_at': '2026-06-10T23:00:00Z',
        'status': 'completed',
        'created_at': '2026-06-09T08:00:00Z',
      });
      expect(mappedWithoutUpdatedAt.updatedAt, isNull);
      expect(mappedWithoutUpdatedAt, isNot(equals(mappedWithUpdatedAt)));

      final copied = mappedWithoutUpdatedAt.copyWith(
        updatedAt: DateTime.utc(2026, 6, 10, 22, 15),
      );
      expect(copied, equals(mappedWithUpdatedAt));
      expect(copied.hashCode, equals(mappedWithUpdatedAt.hashCode));
    });

    test('watchScheduleRows allocates unique Realtime channel names across overlapping subscriptions', () async {
      final client = _RecordingScheduleSupabaseClient();
      final dataSource = SupabaseScheduleRepository.createRemoteDataSourceForTest(
        client: client,
        scheduleRowsFetcher: ({
          required String siteId,
          required DateTime rangeStart,
          required DateTime rangeEnd,
        }) async =>
            const <Map<String, dynamic>>[],
      );

      final rangeStart = DateTime.utc(2026, 6, 10);
      final rangeEnd = DateTime.utc(2026, 6, 11);

      final sub1 = dataSource
          .watchScheduleRows(
            siteId: 'site-1',
            rangeStart: rangeStart,
            rangeEnd: rangeEnd,
          )
          .listen((_) {});
      final sub2 = dataSource
          .watchScheduleRows(
            siteId: 'site-1',
            rangeStart: rangeStart,
            rangeEnd: rangeEnd,
          )
          .listen((_) {});

      await Future<void>.delayed(Duration.zero);

      expect(client.createdChannels, hasLength(2));
      final firstChannel = client.createdChannels[0];
      final secondChannel = client.createdChannels[1];
      expect(firstChannel.name, startsWith('patrol_schedules:site-1:'));
      expect(secondChannel.name, startsWith('patrol_schedules:site-1:'));
      expect(firstChannel.name, isNot(secondChannel.name));

      await sub1.cancel();
      expect(client.removedChannelNames, [firstChannel.name]);
      expect(secondChannel.removed, isFalse);

      await sub2.cancel();
      expect(client.removedChannelNames, [
        firstChannel.name,
        secondChannel.name,
      ]);
    });
  });
}
