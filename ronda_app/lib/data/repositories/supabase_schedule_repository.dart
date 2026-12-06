import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/remote/dto_mappers.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:ronda_app/domain/repositories/schedule_repository.dart';
import 'package:ronda_app/domain/services/auto_scheduler_service.dart';
import 'package:ronda_app/domain/services/shift_collision_rules.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Remote data source abstraction for schedule, swap, and Buku Mutasi operations.
abstract interface class ScheduleRemoteDataSource {
  String? get currentUserId;

  Stream<List<Map<String, dynamic>>> watchShiftTemplateRows(String siteId);

  Future<List<Map<String, dynamic>>> fetchShiftTemplateRows(String siteId);

  Future<Map<String, dynamic>> upsertShiftTemplateRow({
    String? templateId,
    required Map<String, dynamic> payload,
  });

  Future<bool> hasSchedulesForTemplate(String templateId);

  Future<void> deleteShiftTemplateRow(String templateId);

  Future<void> deactivateShiftTemplateRow(String templateId);

  Stream<List<Map<String, dynamic>>> watchScheduleRows({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  });

  Future<List<Map<String, dynamic>>> fetchScheduleRows({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  });

  Future<List<Map<String, dynamic>>> insertScheduleRows(
    List<Map<String, dynamic>> rows,
  );

  Future<Map<String, dynamic>> insertScheduleRow(Map<String, dynamic> row);

  Future<void> updateScheduleStatusRow({
    required String scheduleId,
    required String status,
  });

  Future<void> deleteScheduleRow(String scheduleId);

  Stream<List<Map<String, dynamic>>> watchShiftSwapRows(String siteId);

  Future<List<Map<String, dynamic>>> fetchPendingSwapRowsForSchedule(
    String scheduleId,
  );

  Future<Map<String, dynamic>?> fetchScheduleRowById(String scheduleId);

  Future<Map<String, dynamic>> insertShiftSwapRow(Map<String, dynamic> payload);

  Future<Map<String, dynamic>> rpcAcceptShiftSwap(String swapId);

  Future<Map<String, dynamic>> updateShiftSwapRow({
    required String swapId,
    required Map<String, dynamic> updates,
  });

  Stream<List<Map<String, dynamic>>> watchHandoverRows(String siteId);

  Future<void> uploadHandoverPhoto({
    required String storagePath,
    required Uint8List bytes,
  });

  Future<Map<String, dynamic>> insertHandoverRow(Map<String, dynamic> payload);

  Future<Map<String, dynamic>> updateHandoverRow({
    required String handoverId,
    required Map<String, dynamic> updates,
  });

  Future<List<Map<String, dynamic>>> fetchProfilesByIds(List<String> userIds);
}

typedef _ScheduleRowsFetcher = Future<List<Map<String, dynamic>>> Function({
  required String siteId,
  required DateTime rangeStart,
  required DateTime rangeEnd,
});

class _SupabaseScheduleRemoteDataSource implements ScheduleRemoteDataSource {
  const _SupabaseScheduleRemoteDataSource(
    this._client, {
    this.scheduleRowsFetcher,
  });

  static int _channelCounter = 0;

  final SupabaseClient _client;
  final _ScheduleRowsFetcher? scheduleRowsFetcher;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Stream<List<Map<String, dynamic>>> watchShiftTemplateRows(String siteId) {
    return _watchTable(
      channelName: 'shift_templates:$siteId',
      table: 'shift_templates',
      siteId: siteId,
      fetcher: () => fetchShiftTemplateRows(siteId),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> fetchShiftTemplateRows(
    String siteId,
  ) async {
    final rows = await _client
        .from('shift_templates')
        .select()
        .eq('site_id', siteId)
        .order('start_time', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<Map<String, dynamic>> upsertShiftTemplateRow({
    String? templateId,
    required Map<String, dynamic> payload,
  }) {
    if (templateId != null && templateId.isNotEmpty) {
      return _client
          .from('shift_templates')
          .update(payload)
          .eq('id', templateId)
          .select()
          .single();
    }
    return _client.from('shift_templates').insert(payload).select().single();
  }

  @override
  Future<bool> hasSchedulesForTemplate(String templateId) async {
    final rows = await _client
        .from('patrol_schedules')
        .select('id')
        .eq('template_id', templateId)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<void> deleteShiftTemplateRow(String templateId) async {
    await _client.from('shift_templates').delete().eq('id', templateId);
  }

  @override
  Future<void> deactivateShiftTemplateRow(String templateId) async {
    await _client
        .from('shift_templates')
        .update(const <String, dynamic>{'is_active': false})
        .eq('id', templateId);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchScheduleRows({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    return _watchTable(
      channelName: 'patrol_schedules:$siteId',
      table: 'patrol_schedules',
      siteId: siteId,
      fetcher: () => fetchScheduleRows(
        siteId: siteId,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      ),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> fetchScheduleRows({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    final overrideFetcher = scheduleRowsFetcher;
    if (overrideFetcher != null) {
      return List<Map<String, dynamic>>.from(
        await overrideFetcher(
          siteId: siteId,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
        ),
      );
    }
    final rows = await _client
        .from('patrol_schedules')
        .select('*, profiles(full_name)')
        .eq('site_id', siteId)
        .gte('shift_date', _formatIsoDate(rangeStart))
        .lte('shift_date', _formatIsoDate(rangeEnd))
        .order('starts_at', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> insertScheduleRows(
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) {
      return const <Map<String, dynamic>>[];
    }
    final inserted = await _client
        .from('patrol_schedules')
        .insert(rows)
        .select('*, profiles(full_name)');
    return List<Map<String, dynamic>>.from(inserted);
  }

  @override
  Future<Map<String, dynamic>> insertScheduleRow(Map<String, dynamic> row) {
    return _client
        .from('patrol_schedules')
        .insert(row)
        .select('*, profiles(full_name)')
        .single();
  }

  @override
  Future<void> updateScheduleStatusRow({
    required String scheduleId,
    required String status,
  }) async {
    await _client
        .from('patrol_schedules')
        .update(<String, dynamic>{'status': status})
        .eq('id', scheduleId);
  }

  @override
  Future<void> deleteScheduleRow(String scheduleId) async {
    await _client.from('patrol_schedules').delete().eq('id', scheduleId);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchShiftSwapRows(String siteId) {
    return _watchTable(
      channelName: 'shift_swaps:$siteId',
      table: 'shift_swaps',
      siteId: siteId,
      fetcher: () async {
        final rows = await _client
            .from('shift_swaps')
            .select()
            .eq('site_id', siteId)
            .order('created_at', ascending: false);
        return List<Map<String, dynamic>>.from(rows);
      },
    );
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPendingSwapRowsForSchedule(
    String scheduleId,
  ) async {
    final rows = await _client
        .from('shift_swaps')
        .select()
        .eq('schedule_id', scheduleId)
        .eq('status', SwapStatus.pending.value);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<Map<String, dynamic>?> fetchScheduleRowById(String scheduleId) {
    return _client
        .from('patrol_schedules')
        .select('*, profiles(full_name)')
        .eq('id', scheduleId)
        .maybeSingle();
  }

  @override
  Future<Map<String, dynamic>> insertShiftSwapRow(
    Map<String, dynamic> payload,
  ) {
    return _client.from('shift_swaps').insert(payload).select().single();
  }

  @override
  Future<Map<String, dynamic>> rpcAcceptShiftSwap(String swapId) async {
    final result = await _client.rpc(
      'accept_shift_swap',
      params: <String, dynamic>{'p_swap_id': swapId},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Future<Map<String, dynamic>> updateShiftSwapRow({
    required String swapId,
    required Map<String, dynamic> updates,
  }) {
    return _client
        .from('shift_swaps')
        .update(updates)
        .eq('id', swapId)
        .select()
        .single();
  }

  @override
  Stream<List<Map<String, dynamic>>> watchHandoverRows(String siteId) {
    return _watchTable(
      channelName: 'shift_handovers:$siteId',
      table: 'shift_handovers',
      siteId: siteId,
      fetcher: () async {
        final rows = await _client
            .from('shift_handovers')
            .select()
            .eq('site_id', siteId)
            .order('created_at', ascending: false);
        return List<Map<String, dynamic>>.from(rows);
      },
    );
  }

  @override
  Future<void> uploadHandoverPhoto({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    await _client.storage
        .from(SupabaseCheckinRemoteUploader.patrolEvidenceBucket)
        .uploadBinary(
          storagePath,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );
  }

  @override
  Future<Map<String, dynamic>> insertHandoverRow(Map<String, dynamic> payload) {
    return _client
        .from('shift_handovers')
        .upsert(payload, onConflict: 'client_event_id')
        .select()
        .single();
  }

  @override
  Future<Map<String, dynamic>> updateHandoverRow({
    required String handoverId,
    required Map<String, dynamic> updates,
  }) {
    return _client
        .from('shift_handovers')
        .update(updates)
        .eq('id', handoverId)
        .select()
        .single();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    if (userIds.isEmpty) {
      return const <Map<String, dynamic>>[];
    }
    final rows =
        await _client.from('profiles').select('id, full_name').inFilter('id', userIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  Stream<List<Map<String, dynamic>>> _watchTable({
    required String channelName,
    required String table,
    required String siteId,
    required Future<List<Map<String, dynamic>>> Function() fetcher,
  }) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    RealtimeChannel? channel;

    Future<void> emitLatest() async {
      try {
        final rows = await fetcher();
        if (!controller.isClosed) {
          controller.add(rows);
        }
      } catch (error, stackTrace) {
        if (!controller.isClosed) {
          controller.addError(mapSupabaseError(error, stackTrace), stackTrace);
        }
      }
    }

    controller = StreamController<List<Map<String, dynamic>>>(
      onListen: () {
        emitLatest();
        channel = _client
            .channel('$channelName:${++_channelCounter}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: table,
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'site_id',
                value: siteId,
              ),
              callback: (_) => emitLatest(),
            )
            .subscribe();
      },
      onCancel: () async {
        final active = channel;
        if (active != null) {
          await _client.removeChannel(active);
        }
      },
    );

    return controller.stream;
  }

  static String _formatIsoDate(DateTime date) {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd';
  }
}

/// Supabase-backed implementation of [ScheduleRepository] with collision checks,
/// atomic `accept_shift_swap` RPC, and offline-capable Buku Mutasi handovers.
class SupabaseScheduleRepository implements ScheduleRepository {
  SupabaseScheduleRepository({
    required SupabaseClient client,
    OfflineQueueStore? queueStore,
    ConnectivityMonitor? connectivityMonitor,
    LocalPhotoReader? photoReader,
    LocalPhotoDeleter? photoDeleter,
    DateTime Function()? clock,
    Uuid? uuid,
  }) : this.withDataSource(
          remoteDataSource: _SupabaseScheduleRemoteDataSource(client),
          queueStore: queueStore,
          connectivityMonitor: connectivityMonitor,
          photoReader: photoReader,
          photoDeleter: photoDeleter,
          clock: clock,
          uuid: uuid,
        );

  SupabaseScheduleRepository.withDataSource({
    required ScheduleRemoteDataSource remoteDataSource,
    this._queueStore,
    ConnectivityMonitor? connectivityMonitor,
    LocalPhotoReader? photoReader,
    LocalPhotoDeleter? photoDeleter,
    DateTime Function()? clock,
    Uuid? uuid,
  })  : _remote = remoteDataSource,
        _connectivityMonitor = connectivityMonitor ?? ConnectivityPlusMonitor(),
        _photoReader = photoReader ?? _defaultReadPhoto,
        _photoDeleter = photoDeleter ?? _defaultDeletePhoto,
        _clock = clock ?? _defaultUtcClock,
        _uuid = uuid ?? const Uuid();

  static final RegExp _timePattern = RegExp(
    r'^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9])?$',
  );

  @visibleForTesting
  static ScheduleRemoteDataSource createRemoteDataSourceForTest({
    required SupabaseClient client,
    Future<List<Map<String, dynamic>>> Function({
      required String siteId,
      required DateTime rangeStart,
      required DateTime rangeEnd,
    })?
    scheduleRowsFetcher,
  }) {
    return _SupabaseScheduleRemoteDataSource(
      client,
      scheduleRowsFetcher: scheduleRowsFetcher,
    );
  }

  final ScheduleRemoteDataSource _remote;
  final OfflineQueueStore? _queueStore;
  final ConnectivityMonitor _connectivityMonitor;
  final LocalPhotoReader _photoReader;
  final LocalPhotoDeleter _photoDeleter;
  final DateTime Function() _clock;
  final Uuid _uuid;

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  static Future<Uint8List> _defaultReadPhoto(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const StorageFailure(
        message: 'Foto lampiran serah terima tidak ditemukan di perangkat.',
        code: 'HANDOVER_PHOTO_MISSING',
      );
    }
    return file.readAsBytes();
  }

  static Future<void> _defaultDeletePhoto(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup after server persistence.
    }
  }

  @override
  Stream<List<ShiftTemplate>> watchShiftTemplates(String siteId) {
    return _remote.watchShiftTemplateRows(siteId).map(
          (rows) => rows
              .map(DtoMappers.shiftTemplateFromMap)
              .toList(growable: false),
        );
  }

  @override
  Future<ShiftTemplate> saveShiftTemplate({
    String? templateId,
    required String siteId,
    required String name,
    required String startTime,
    required String endTime,
    required bool isOvernight,
    bool isActive = true,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.length < 2) {
      throw const ValidationFailure(
        message: 'Nama template shift minimal 2 karakter.',
        code: 'TEMPLATE_INVALID_NAME',
      );
    }
    final normalizedStart = startTime.trim();
    final normalizedEnd = endTime.trim();
    if (!_timePattern.hasMatch(normalizedStart) ||
        !_timePattern.hasMatch(normalizedEnd)) {
      throw const ValidationFailure(
        message: 'Format jam shift harus HH:mm (contoh: 22:00).',
        code: 'TEMPLATE_INVALID_TIME',
      );
    }

    final formattedStart = ShiftTemplate.formatHhMm(normalizedStart);
    final formattedEnd = ShiftTemplate.formatHhMm(normalizedEnd);

    try {
      String? resolvedTemplateId = templateId?.trim();
      if ((resolvedTemplateId == null || resolvedTemplateId.isEmpty) &&
          isActive) {
        final existingRows = await _remote.fetchShiftTemplateRows(siteId);
        resolvedTemplateId = _findMatchingActiveTemplateId(
          existingRows: existingRows,
          name: trimmedName,
          startTime: formattedStart,
          endTime: formattedEnd,
          isOvernight: isOvernight,
        );
      }

      final row = await _remote.upsertShiftTemplateRow(
        templateId: resolvedTemplateId,
        payload: <String, dynamic>{
          'site_id': siteId,
          'name': trimmedName,
          'start_time': formattedStart,
          'end_time': formattedEnd,
          'is_overnight': isOvernight,
          'is_active': isActive,
        },
      );
      return DtoMappers.shiftTemplateFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<void> deactivateShiftTemplate(String templateId) async {
    final trimmedId = templateId.trim();
    if (trimmedId.isEmpty) {
      throw const ValidationFailure(
        message: 'ID template shift wajib diisi.',
        code: 'TEMPLATE_ID_REQUIRED',
      );
    }

    try {
      final isReferenced = await _remote.hasSchedulesForTemplate(trimmedId);
      if (isReferenced) {
        await _remote.deactivateShiftTemplateRow(trimmedId);
        return;
      }

      try {
        await _remote.deleteShiftTemplateRow(trimmedId);
      } on PostgrestException {
        // Fall back to soft deactivation if a concurrent schedule reference blocks deletion.
        await _remote.deactivateShiftTemplateRow(trimmedId);
      }
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  static String? _findMatchingActiveTemplateId({
    required List<Map<String, dynamic>> existingRows,
    required String name,
    required String startTime,
    required String endTime,
    required bool isOvernight,
  }) {
    final targetName = name.toLowerCase();
    String? timeMatchId;

    for (final row in existingRows) {
      final rowActive = row['is_active'] as bool? ?? true;
      if (!rowActive) {
        continue;
      }
      final id = (row['id'] as String?)?.trim();
      if (id == null || id.isEmpty) {
        continue;
      }
      final rowName = ((row['name'] as String?) ?? '').trim().toLowerCase();
      if (rowName == targetName) {
        return id;
      }
      if (timeMatchId == null) {
        final rowStart = ShiftTemplate.formatHhMm(
          (row['start_time'] as String?) ?? '',
        );
        final rowEnd = ShiftTemplate.formatHhMm(
          (row['end_time'] as String?) ?? '',
        );
        final rowOvernight = row['is_overnight'] as bool? ?? false;
        if (rowStart == startTime &&
            rowEnd == endTime &&
            rowOvernight == isOvernight) {
          timeMatchId = id;
        }
      }
    }
    return timeMatchId;
  }

  @override
  Stream<List<PatrolSchedule>> watchSchedules({
    required String siteId,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    return _remote
        .watchScheduleRows(
          siteId: siteId,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
        )
        .map(
          (rows) => rows
              .map(DtoMappers.patrolScheduleFromMap)
              .toList(growable: false),
        );
  }

  @override
  Future<List<PatrolSchedule>> generateAutoSchedule({
    required String siteId,
    required AutoScheduleConfig config,
  }) async {
    if (config.officersPerShift < 1) {
      throw const ValidationFailure(
        message: 'Jumlah petugas per shift minimal 1.',
        code: 'SCHED_INVALID_SLOTS',
      );
    }

    try {
      // Pad range by 1 day on both sides to catch overnight boundary overlaps.
      final existingRows = await _remote.fetchScheduleRows(
        siteId: siteId,
        rangeStart: config.startDate.subtract(const Duration(days: 1)),
        rangeEnd: config.endDate.add(const Duration(days: 1)),
      );
      final existing = existingRows
          .map(DtoMappers.patrolScheduleFromMap)
          .toList(growable: false);

      final rawDrafts = AutoSchedulerService.generate(
        siteId: siteId,
        config: config,
        existingSchedules: existing,
      );

      if (rawDrafts.isEmpty) {
        return const <PatrolSchedule>[];
      }

      // Cap total crew per shift window at officersPerShift and guard against officer overlaps.
      final occupied = <PatrolSchedule>[...existing];
      final acceptedDrafts = <GeneratedShiftDraft>[];
      var syntheticCounter = 0;

      for (final draft in rawDrafts) {
        final existingInSlot = occupied.where((s) {
          if (s.siteId != siteId || !s.status.countsForCollision) {
            return false;
          }
          if (s.startsAt.toUtc() != draft.startsAt.toUtc() ||
              s.endsAt.toUtc() != draft.endsAt.toUtc()) {
            return false;
          }
          return s.templateId == draft.templateId ||
              s.shiftName.trim().toLowerCase() ==
                  draft.shiftName.trim().toLowerCase();
        }).length;

        if (existingInSlot >= config.officersPerShift) {
          continue;
        }
        if (ShiftCollisionRules.hasOfficerCollision(
          siteId: siteId,
          officerId: draft.officerId,
          startsAt: draft.startsAt,
          endsAt: draft.endsAt,
          existingSchedules: occupied,
        )) {
          continue;
        }

        acceptedDrafts.add(draft);
        occupied.add(
          PatrolSchedule(
            id: 'accepted-draft-${syntheticCounter++}',
            siteId: siteId,
            officerId: draft.officerId,
            templateId: draft.templateId,
            shiftName: draft.shiftName,
            shiftDate: draft.shiftDate,
            startsAt: draft.startsAt,
            endsAt: draft.endsAt,
            status: ScheduleStatus.scheduled,
            createdAt: draft.shiftDate,
          ),
        );
      }

      if (acceptedDrafts.isEmpty) {
        return const <PatrolSchedule>[];
      }

      final insertedRows = await _remote.insertScheduleRows(
        acceptedDrafts.map((d) => d.toInsertMap()).toList(growable: false),
      );
      final missingNameOfficerIds = <String>{
        for (final row in insertedRows)
          if (row['officer_name'] == null &&
              row['profiles'] == null &&
              row['officer_id'] is String &&
              (row['officer_id'] as String).isNotEmpty)
            row['officer_id'] as String,
      };
      final namesById = await _fetchProfileNames(
        missingNameOfficerIds.toList(growable: false),
      );

      return insertedRows.map((row) {
        final enriched = Map<String, dynamic>.from(row);
        final officerId = row['officer_id'] as String?;
        if (officerId != null &&
            enriched['officer_name'] == null &&
            enriched['profiles'] == null &&
            namesById.containsKey(officerId)) {
          enriched['officer_name'] = namesById[officerId];
        }
        return DtoMappers.patrolScheduleFromMap(enriched);
      }).toList(growable: false);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<PatrolSchedule> assignManualShift({
    required String siteId,
    required String officerId,
    String? templateId,
    required String shiftName,
    required DateTime shiftDate,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final trimmedName = shiftName.trim();
    if (trimmedName.length < 2) {
      throw const ValidationFailure(
        message: 'Nama shift minimal 2 karakter.',
        code: 'SCHEDULE_INVALID_NAME',
      );
    }
    if (!endsAt.isAfter(startsAt)) {
      throw const ValidationFailure(
        message: 'Waktu selesai shift harus setelah waktu mulai.',
        code: 'SCHEDULE_INVALID_WINDOW',
      );
    }

    try {
      final nearbyRows = await _remote.fetchScheduleRows(
        siteId: siteId,
        rangeStart: shiftDate.subtract(const Duration(days: 1)),
        rangeEnd: shiftDate.add(const Duration(days: 1)),
      );
      final nearbySchedules = nearbyRows
          .map(DtoMappers.patrolScheduleFromMap)
          .toList(growable: false);

      if (ShiftCollisionRules.hasOfficerCollision(
        siteId: siteId,
        officerId: officerId,
        startsAt: startsAt,
        endsAt: endsAt,
        existingSchedules: nearbySchedules,
      )) {
        throw const ConflictFailure(
          message:
              'Petugas sudah memiliki jadwal patroli yang bentrok pada rentang waktu tersebut.',
          code: 'SCHEDULE_OFFICER_COLLISION',
        );
      }

      final yyyy = shiftDate.year.toString().padLeft(4, '0');
      final mm = shiftDate.month.toString().padLeft(2, '0');
      final dd = shiftDate.day.toString().padLeft(2, '0');

      final row = await _remote.insertScheduleRow(<String, dynamic>{
        'site_id': siteId,
        'officer_id': officerId,
        'template_id': ?templateId,
        'shift_name': trimmedName,
        'shift_date': '$yyyy-$mm-$dd',
        'starts_at': startsAt.toUtc().toIso8601String(),
        'ends_at': endsAt.toUtc().toIso8601String(),
        'status': ScheduleStatus.scheduled.value,
      });
      return DtoMappers.patrolScheduleFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<void> updateScheduleStatus({
    required String scheduleId,
    required ScheduleStatus status,
  }) async {
    try {
      await _remote.updateScheduleStatusRow(
        scheduleId: scheduleId,
        status: status.value,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<void> deleteSchedule(String scheduleId) async {
    try {
      await _remote.deleteScheduleRow(scheduleId);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Stream<List<ShiftSwap>> watchShiftSwaps(String siteId) {
    return _remote.watchShiftSwapRows(siteId).asyncMap((rows) async {
      try {
        final userIds = <String>{};
        for (final row in rows) {
          final req = row['requester_id'] as String?;
          final tgt = row['target_officer_id'] as String?;
          if (req != null && req.isNotEmpty) {
            userIds.add(req);
          }
          if (tgt != null && tgt.isNotEmpty) {
            userIds.add(tgt);
          }
        }
        final namesById = await _fetchProfileNames(userIds.toList());
        final now = _clock().toUtc();

        return rows.map((row) {
          final enriched = Map<String, dynamic>.from(row)
            ..['requester_name'] = namesById[row['requester_id']]
            ..['target_officer_name'] = namesById[row['target_officer_id']];
          final swap = DtoMappers.shiftSwapFromMap(enriched);
          if (swap.status == SwapStatus.pending && swap.isExpiredAt(now)) {
            return ShiftSwap(
              id: swap.id,
              siteId: swap.siteId,
              scheduleId: swap.scheduleId,
              requesterId: swap.requesterId,
              targetOfficerId: swap.targetOfficerId,
              targetScheduleId: swap.targetScheduleId,
              reason: swap.reason,
              status: SwapStatus.expired,
              expiresAt: swap.expiresAt,
              respondedAt: swap.respondedAt,
              createdAt: swap.createdAt,
              requesterName: swap.requesterName,
              targetOfficerName: swap.targetOfficerName,
            );
          }
          return swap;
        }).toList(growable: false);
      } catch (error, stackTrace) {
        throw mapSupabaseError(error, stackTrace);
      }
    });
  }

  @override
  Future<ShiftSwap> requestShiftSwap({
    required String siteId,
    required String scheduleId,
    required String targetOfficerId,
    String? targetScheduleId,
    required String reason,
  }) async {
    final requesterId = _requireUserId();
    final trimmedReason = reason.trim();
    if (trimmedReason.length < 3) {
      throw const ValidationFailure(
        message: 'Alasan tukar shift minimal 3 karakter.',
        code: 'SWAP_INVALID_REASON',
      );
    }

    try {
      final sourceRow = await _remote.fetchScheduleRowById(scheduleId);
      if (sourceRow == null) {
        throw const NotFoundFailure(
          message: 'Jadwal shift yang dipilih tidak ditemukan.',
          code: 'SWAP_SCHEDULE_NOT_FOUND',
        );
      }
      final sourceSchedule = DtoMappers.patrolScheduleFromMap(sourceRow);

      PatrolSchedule? targetSchedule;
      if (targetScheduleId != null && targetScheduleId.isNotEmpty) {
        final targetRow = await _remote.fetchScheduleRowById(targetScheduleId);
        if (targetRow == null) {
          throw const NotFoundFailure(
            message: 'Jadwal balasan tidak ditemukan.',
            code: 'SWAP_TARGET_SCHEDULE_NOT_FOUND',
          );
        }
        targetSchedule = DtoMappers.patrolScheduleFromMap(targetRow);
      }

      final rangeStart = targetSchedule != null &&
              targetSchedule.shiftDate.isBefore(sourceSchedule.shiftDate)
          ? targetSchedule.shiftDate.subtract(const Duration(days: 1))
          : sourceSchedule.shiftDate.subtract(const Duration(days: 1));
      final rangeEnd = targetSchedule != null &&
              targetSchedule.shiftDate.isAfter(sourceSchedule.shiftDate)
          ? targetSchedule.shiftDate.add(const Duration(days: 1))
          : sourceSchedule.shiftDate.add(const Duration(days: 1));

      final siteScheduleRows = await _remote.fetchScheduleRows(
        siteId: siteId,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      );
      final siteSchedules = siteScheduleRows
          .map(DtoMappers.patrolScheduleFromMap)
          .toList(growable: false);

      final pendingRows =
          await _remote.fetchPendingSwapRowsForSchedule(scheduleId);
      final pendingSwaps = pendingRows
          .map(DtoMappers.shiftSwapFromMap)
          .toList(growable: false);

      final validation = ShiftCollisionRules.validateSwapRequest(
        sourceSchedule: sourceSchedule,
        requesterId: requesterId,
        targetOfficerId: targetOfficerId,
        targetSchedule: targetSchedule,
        now: _clock().toUtc(),
        siteSchedules: siteSchedules,
        existingSwaps: pendingSwaps,
      );

      if (!validation.isValid) {
        final message =
            validation.message ?? 'Permintaan tukar shift tidak dapat diproses.';
        if (validation.violation == ShiftSwapViolation.existingPendingSwap ||
            validation.violation == ShiftSwapViolation.targetOfficerCollision ||
            validation.violation ==
                ShiftSwapViolation.requesterReciprocalCollision) {
          throw ConflictFailure(
            message: message,
            code: validation.violation!.name.toUpperCase(),
          );
        }
        throw ValidationFailure(
          message: message,
          code: validation.violation?.name.toUpperCase() ?? 'SWAP_INVALID',
        );
      }

      final expiresAt =
          ShiftCollisionRules.computeSwapExpiresAt(sourceSchedule.startsAt);
      final inserted = await _remote.insertShiftSwapRow(<String, dynamic>{
        'site_id': siteId,
        'schedule_id': scheduleId,
        'requester_id': requesterId,
        'target_officer_id': targetOfficerId,
        'target_schedule_id': ?targetScheduleId,
        'reason': trimmedReason,
        'status': SwapStatus.pending.value,
        'expires_at': expiresAt.toUtc().toIso8601String(),
      });
      return DtoMappers.shiftSwapFromMap(inserted);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<ShiftSwap> respondShiftSwap({
    required String swapId,
    required bool accept,
  }) async {
    _requireUserId();
    try {
      if (accept) {
        final row = await _remote.rpcAcceptShiftSwap(swapId);
        return DtoMappers.shiftSwapFromMap(row);
      }

      final row = await _remote.updateShiftSwapRow(
        swapId: swapId,
        updates: <String, dynamic>{
          'status': SwapStatus.rejected.value,
          'responded_at': _clock().toUtc().toIso8601String(),
        },
      );
      return DtoMappers.shiftSwapFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Stream<List<ShiftHandover>> watchHandovers(String siteId) {
    return _remote.watchHandoverRows(siteId).asyncMap((rows) async {
      try {
        final userIds = <String>{};
        for (final row in rows) {
          final author = row['author_id'] as String?;
          final ack = row['acknowledged_by'] as String?;
          if (author != null && author.isNotEmpty) {
            userIds.add(author);
          }
          if (ack != null && ack.isNotEmpty) {
            userIds.add(ack);
          }
        }
        final namesById = await _fetchProfileNames(userIds.toList());
        return rows.map((row) {
          final enriched = Map<String, dynamic>.from(row)
            ..['author_name'] = namesById[row['author_id']]
            ..['acknowledged_by_name'] = namesById[row['acknowledged_by']];
          return DtoMappers.shiftHandoverFromMap(enriched);
        }).toList(growable: false);
      } catch (error, stackTrace) {
        throw mapSupabaseError(error, stackTrace);
      }
    });
  }

  @override
  Future<ShiftHandover> submitHandover({
    required String siteId,
    String? fromScheduleId,
    required String summary,
    String assetStatus = '',
    String? localPhotoPath,
    String? clientEventId,
  }) async {
    final authorId = _requireUserId();
    final trimmedSummary = summary.trim();
    if (trimmedSummary.length < 3) {
      throw const ValidationFailure(
        message: 'Ringkasan serah terima shift minimal 3 karakter.',
        code: 'HANDOVER_INVALID_SUMMARY',
      );
    }

    final eventId =
        (clientEventId != null && clientEventId.trim().isNotEmpty)
            ? clientEventId.trim()
            : _uuid.v4();
    final trimmedAssetStatus = assetStatus.trim();
    final isOnline = await _connectivityMonitor.isOnline();

    if (!isOnline && _queueStore != null) {
      return _enqueueOfflineHandover(
        clientEventId: eventId,
        siteId: siteId,
        fromScheduleId: fromScheduleId,
        authorId: authorId,
        summary: trimmedSummary,
        assetStatus: trimmedAssetStatus,
        localPhotoPath: localPhotoPath,
      );
    }

    try {
      String? remotePhotoPath;
      if (localPhotoPath != null && localPhotoPath.trim().isNotEmpty) {
        final bytes = await _photoReader(localPhotoPath);
        remotePhotoPath = '$siteId/handovers/$authorId/$eventId.jpg';
        await _remote.uploadHandoverPhoto(
          storagePath: remotePhotoPath,
          bytes: bytes,
        );
      }

      final row = await _remote.insertHandoverRow(<String, dynamic>{
        'site_id': siteId,
        'from_schedule_id': ?fromScheduleId,
        'author_id': authorId,
        'summary': trimmedSummary,
        'asset_status': trimmedAssetStatus,
        'photo_path': ?remotePhotoPath,
        'client_event_id': eventId,
      });

      if (localPhotoPath != null && localPhotoPath.trim().isNotEmpty) {
        await _photoDeleter(localPhotoPath);
      }
      return DtoMappers.shiftHandoverFromMap(row);
    } catch (error, stackTrace) {
      final failure = mapSupabaseError(error, stackTrace);
      if (failure is NetworkFailure && _queueStore != null) {
        return _enqueueOfflineHandover(
          clientEventId: eventId,
          siteId: siteId,
          fromScheduleId: fromScheduleId,
          authorId: authorId,
          summary: trimmedSummary,
          assetStatus: trimmedAssetStatus,
          localPhotoPath: localPhotoPath,
          lastError: failure.message,
        );
      }
      throw failure;
    }
  }

  /// Flushes any locally queued Buku Mutasi handovers once connectivity returns.
  Future<int> flushOfflineHandovers({String? siteId}) async {
    final store = _queueStore;
    if (store == null) {
      return 0;
    }
    final pending = await store.fetchPendingHandovers(siteId: siteId);
    var synced = 0;

    for (final item in pending) {
      try {
        String? remotePhotoPath;
        if (item.localPhotoPath != null && item.localPhotoPath!.isNotEmpty) {
          final bytes = await _photoReader(item.localPhotoPath!);
          remotePhotoPath =
              '${item.siteId}/handovers/${item.authorId}/${item.clientEventId}.jpg';
          await _remote.uploadHandoverPhoto(
            storagePath: remotePhotoPath,
            bytes: bytes,
          );
        }

        await _remote.insertHandoverRow(<String, dynamic>{
          'site_id': item.siteId,
          'from_schedule_id': ?item.fromScheduleId,
          'author_id': item.authorId,
          'summary': item.summary,
          'asset_status': item.assetStatus,
          'photo_path': ?remotePhotoPath,
          'client_event_id': item.clientEventId,
        });

        await store.deleteHandover(item.clientEventId);
        if (item.localPhotoPath != null && item.localPhotoPath!.isNotEmpty) {
          await _photoDeleter(item.localPhotoPath!);
        }
        synced++;
      } catch (_) {
        // Keep failed item in SQLite queue for the next retry pass.
      }
    }
    return synced;
  }

  @override
  Future<ShiftHandover> acknowledgeHandover(String handoverId) async {
    final userId = _requireUserId();
    try {
      final row = await _remote.updateHandoverRow(
        handoverId: handoverId,
        updates: <String, dynamic>{
          'acknowledged_by': userId,
          'acknowledged_at': _clock().toUtc().toIso8601String(),
        },
      );
      return DtoMappers.shiftHandoverFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  Future<ShiftHandover> _enqueueOfflineHandover({
    required String clientEventId,
    required String siteId,
    required String? fromScheduleId,
    required String authorId,
    required String summary,
    required String assetStatus,
    required String? localPhotoPath,
    String? lastError,
  }) async {
    final now = _clock().toUtc();
    await _queueStore!.enqueueHandover(
      QueuedHandoverRecord(
        clientEventId: clientEventId,
        siteId: siteId,
        fromScheduleId: fromScheduleId,
        authorId: authorId,
        summary: summary,
        assetStatus: assetStatus,
        localPhotoPath: localPhotoPath,
        syncState: OfflineSyncState.pending,
        retryCount: 0,
        lastError: lastError,
        createdAt: now,
      ),
    );
    return ShiftHandover(
      id: clientEventId,
      siteId: siteId,
      fromScheduleId: fromScheduleId,
      authorId: authorId,
      summary: summary,
      assetStatus: assetStatus,
      photoPath: localPhotoPath,
      clientEventId: clientEventId,
      createdAt: now,
    );
  }

  Future<Map<String, String>> _fetchProfileNames(List<String> userIds) async {
    if (userIds.isEmpty) {
      return const <String, String>{};
    }
    final rows = await _remote.fetchProfilesByIds(userIds);
    return <String, String>{
      for (final r in rows)
        if (r['id'] is String && r['full_name'] is String)
          r['id'] as String: r['full_name'] as String,
    };
  }

  String _requireUserId() {
    final userId = _remote.currentUserId;
    if (userId == null || userId.isEmpty) {
      throw const AuthFailure(
        message: 'Silakan masuk terlebih dahulu untuk mengakses jadwal patroli.',
        code: 'AUTH_REQUIRED',
      );
    }
    return userId;
  }
}
