import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/remote/dto_mappers.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/repositories/sos_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Remote data source abstraction for SOS events, FCM Edge Function dispatch, and device tokens.
abstract interface class SosRemoteDataSource {
  String? get currentUserId;

  Future<Map<String, dynamic>> insertSosRow(Map<String, dynamic> payload);

  Future<Map<String, dynamic>> rpcTriggerNearbySos({
    required double latitude,
    required double longitude,
    required String category,
    required String tier,
    required String addressNote,
    required String note,
  });

  Future<Map<String, dynamic>> rpcBroadcastSosToResidents({
    required String sosId,
    required int radiusMeters,
  });

  Future<void> invokeDispatchSosAlert({
    required String sosId,
    bool isEscalation = false,
  });

  Stream<List<Map<String, dynamic>>> watchSosRows({
    required String siteId,
    required bool activeOnly,
    int limit = 50,
  });

  Future<Map<String, dynamic>?> fetchSosRowById(String sosId);

  Future<Map<String, dynamic>> updateSosRow({
    required String sosId,
    required Map<String, dynamic> updates,
  });

  Future<void> uploadSosResolutionPhoto({
    required String storagePath,
    required Uint8List bytes,
  });

  Future<String> createEvidenceSignedUrl({
    required String storagePath,
    required int expiresInSeconds,
  });

  Future<List<Map<String, dynamic>>> fetchProfilesByIds(List<String> userIds);

  Future<void> rpcRegisterMyDeviceToken({
    required String fcmToken,
    required String platform,
  });

  Future<void> rpcUnregisterMyDeviceToken({
    required String fcmToken,
  });
}

typedef _SosRowsFetcher = Future<List<Map<String, dynamic>>> Function({
  required String siteId,
  required bool activeOnly,
  required int limit,
});

typedef _RpcInvoker = Future<dynamic> Function(
  String fn, {
  Map<String, dynamic>? params,
});

class _SupabaseSosRemoteDataSource implements SosRemoteDataSource {
  const _SupabaseSosRemoteDataSource(
    this._client, {
    this.sosRowsFetcher,
    this.rpcInvoker,
  });

  static int _channelCounter = 0;
  static const Duration _activePollInterval = Duration(seconds: 4);
  static const Duration _idleActiveOnlyPollInterval = Duration(seconds: 10);
  static const Set<String> _activeSosStatuses = <String>{
    'open',
    'acknowledged',
    'on_scene',
  };

  final SupabaseClient _client;
  final _SosRowsFetcher? sosRowsFetcher;
  final _RpcInvoker? rpcInvoker;

  Future<dynamic> _invokeRpc(
    String fn, {
    Map<String, dynamic>? params,
  }) {
    final override = rpcInvoker;
    if (override != null) {
      return override(fn, params: params);
    }
    return _client.rpc(fn, params: params);
  }

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<Map<String, dynamic>> insertSosRow(Map<String, dynamic> payload) {
    return _client.from('sos_events').insert(payload).select().single();
  }

  @override
  Future<Map<String, dynamic>> rpcTriggerNearbySos({
    required double latitude,
    required double longitude,
    required String category,
    required String tier,
    required String addressNote,
    required String note,
  }) async {
    final result = await _client.rpc(
      'trigger_nearby_sos',
      params: <String, dynamic>{
        'p_lat': latitude,
        'p_lng': longitude,
        'p_category': category,
        'p_tier': tier,
        'p_address_note': addressNote,
        'p_note': note,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Future<Map<String, dynamic>> rpcBroadcastSosToResidents({
    required String sosId,
    required int radiusMeters,
  }) async {
    final result = await _client.rpc(
      'broadcast_sos_to_residents',
      params: <String, dynamic>{
        'p_sos_id': sosId,
        'p_radius_m': radiusMeters,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Future<void> invokeDispatchSosAlert({
    required String sosId,
    bool isEscalation = false,
  }) async {
    await _client.functions.invoke(
      'dispatch-sos-alert',
      body: <String, dynamic>{
        'sos_id': sosId,
        'is_escalation': isEscalation,
      },
    );
  }

  @override
  Stream<List<Map<String, dynamic>>> watchSosRows({
    required String siteId,
    required bool activeOnly,
    int limit = 50,
  }) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    RealtimeChannel? channel;
    Timer? activePollTimer;
    Duration? currentPollInterval;
    var isFetching = false;
    var pendingRealtimeRefresh = false;
    var isCancelled = false;

    void stopActivePollTimer() {
      activePollTimer?.cancel();
      activePollTimer = null;
      currentPollInterval = null;
    }

    late Future<void> Function({bool fromRealtime}) emitLatest;

    void syncPollTimer(Duration? desiredInterval) {
      if (isCancelled || controller.isClosed || desiredInterval == null) {
        stopActivePollTimer();
        return;
      }
      if (activePollTimer != null && currentPollInterval == desiredInterval) {
        return;
      }
      activePollTimer?.cancel();
      currentPollInterval = desiredInterval;
      activePollTimer = Timer.periodic(
        desiredInterval,
        (_) => emitLatest(),
      );
    }

    emitLatest = ({bool fromRealtime = false}) async {
      if (isCancelled || controller.isClosed) {
        stopActivePollTimer();
        return;
      }
      if (isFetching) {
        if (fromRealtime) {
          pendingRealtimeRefresh = true;
        }
        return;
      }
      isFetching = true;
      try {
        final List<Map<String, dynamic>> typedRows;
        final overrideFetcher = sosRowsFetcher;
        if (overrideFetcher != null) {
          typedRows = List<Map<String, dynamic>>.from(
            await overrideFetcher(
              siteId: siteId,
              activeOnly: activeOnly,
              limit: limit,
            ),
          );
        } else {
          var query = _client.from('sos_events').select().eq('site_id', siteId);
          if (activeOnly) {
            query = query.inFilter('status', const [
              'open',
              'acknowledged',
              'on_scene',
            ]);
          }
          final rows = await query
              .order('triggered_at', ascending: false)
              .limit(limit);
          typedRows = List<Map<String, dynamic>>.from(rows);
        }

        if (isCancelled || controller.isClosed) {
          stopActivePollTimer();
          return;
        }

        final hasActiveRow = typedRows.any(
          (row) => _activeSosStatuses.contains(row['status']),
        );
        // Keep a 10s watchdog for activeOnly streams because idle cellular WebSockets drop silently.
        final Duration? desiredPollInterval;
        if (hasActiveRow) {
          desiredPollInterval = _activePollInterval;
        } else if (activeOnly) {
          desiredPollInterval = _idleActiveOnlyPollInterval;
        } else {
          desiredPollInterval = null;
        }
        syncPollTimer(desiredPollInterval);

        controller.add(typedRows);
      } catch (error, stackTrace) {
        if (!isCancelled && !controller.isClosed) {
          if (activeOnly && activePollTimer == null) {
            syncPollTimer(_idleActiveOnlyPollInterval);
          }
          controller.addError(mapSupabaseError(error, stackTrace), stackTrace);
        }
      } finally {
        isFetching = false;
        if (isCancelled || controller.isClosed) {
          stopActivePollTimer();
        } else if (pendingRealtimeRefresh) {
          pendingRealtimeRefresh = false;
          unawaited(emitLatest());
        }
      }
    };

    controller = StreamController<List<Map<String, dynamic>>>(
      onListen: () {
        emitLatest();
        final suffix = activeOnly ? 'active' : 'history';
        channel = _client
            .channel('sos_events:$siteId:$suffix:${++_channelCounter}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'sos_events',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'site_id',
                value: siteId,
              ),
              callback: (_) => emitLatest(fromRealtime: true),
            )
            .subscribe();
      },
      onCancel: () async {
        isCancelled = true;
        pendingRealtimeRefresh = false;
        stopActivePollTimer();
        final active = channel;
        channel = null;
        if (active != null) {
          await _client.removeChannel(active);
        }
      },
    );

    return controller.stream;
  }

  @override
  Future<Map<String, dynamic>?> fetchSosRowById(String sosId) {
    return _client.from('sos_events').select().eq('id', sosId).maybeSingle();
  }

  @override
  Future<Map<String, dynamic>> updateSosRow({
    required String sosId,
    required Map<String, dynamic> updates,
  }) {
    return _client
        .from('sos_events')
        .update(updates)
        .eq('id', sosId)
        .select()
        .single();
  }

  @override
  Future<void> uploadSosResolutionPhoto({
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
  Future<String> createEvidenceSignedUrl({
    required String storagePath,
    required int expiresInSeconds,
  }) {
    return _client.storage
        .from(SupabaseCheckinRemoteUploader.patrolEvidenceBucket)
        .createSignedUrl(storagePath, expiresInSeconds);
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

  @override
  Future<void> rpcRegisterMyDeviceToken({
    required String fcmToken,
    required String platform,
  }) async {
    await _invokeRpc(
      'register_my_device_token',
      params: <String, dynamic>{
        'p_fcm_token': fcmToken,
        'p_platform': platform,
      },
    );
  }

  @override
  Future<void> rpcUnregisterMyDeviceToken({
    required String fcmToken,
  }) async {
    await _invokeRpc(
      'unregister_my_device_token',
      params: <String, dynamic>{
        'p_fcm_token': fcmToken,
      },
    );
  }
}

/// Supabase-backed implementation of [SosRepository] with 30-second anti-spam debounce,
/// Edge Function FCM alarm trigger, live response mutations, and device token sync.
class SupabaseSosRepository implements SosRepository {
  SupabaseSosRepository({
    required SupabaseClient client,
    LocalPhotoReader? photoReader,
    DateTime Function()? clock,
  }) : this.withDataSource(
          remoteDataSource: _SupabaseSosRemoteDataSource(client),
          photoReader: photoReader,
          clock: clock,
        );

  SupabaseSosRepository.withDataSource({
    required SosRemoteDataSource remoteDataSource,
    LocalPhotoReader? photoReader,
    DateTime Function()? clock,
  })  : _remote = remoteDataSource,
        _photoReader = photoReader ?? _defaultReadPhoto,
        _clock = clock ?? _defaultUtcClock;

  static const Duration sosCooldown = Duration(seconds: 30);

  @visibleForTesting
  static SosRemoteDataSource createRemoteDataSourceForTest({
    required SupabaseClient client,
    Future<List<Map<String, dynamic>>> Function({
      required String siteId,
      required bool activeOnly,
      required int limit,
    })?
    sosRowsFetcher,
    Future<dynamic> Function(
      String fn, {
      Map<String, dynamic>? params,
    })?
    rpcInvoker,
  }) {
    return _SupabaseSosRemoteDataSource(
      client,
      sosRowsFetcher: sosRowsFetcher,
      rpcInvoker: rpcInvoker,
    );
  }

  final SosRemoteDataSource _remote;
  final LocalPhotoReader _photoReader;
  final DateTime Function() _clock;
  final Map<String, DateTime> _lastTriggeredAtByKey = <String, DateTime>{};

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  static Future<Uint8List> _defaultReadPhoto(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const StorageFailure(
        message: 'Foto bukti penyelesaian SOS tidak ditemukan di perangkat.',
        code: 'SOS_PHOTO_MISSING',
      );
    }
    return file.readAsBytes();
  }

  @override
  Future<SosEvent> triggerSos({
    required String siteId,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    int broadcastRadiusMeters = 200,
    required double latitude,
    required double longitude,
    String addressNote = '',
    String note = '',
  }) async {
    final reporterId = _requireUserId();
    _validateCoordinates(latitude: latitude, longitude: longitude);
    _validateBroadcastRadius(broadcastRadiusMeters);

    final now = _clock().toUtc();
    final debounceKey = '$siteId:$reporterId';
    final previousTrigger = _lastTriggeredAtByKey[debounceKey];
    if (previousTrigger != null && now.difference(previousTrigger) < sosCooldown) {
      throw const ConflictFailure(
        message:
            'Sinyal SOS aktif sudah terkirim. Tunggu 30 detik sebelum mengirim ulang.',
        code: 'SOS_COOLDOWN_ACTIVE',
      );
    }

    try {
      final row = await _remote.insertSosRow(<String, dynamic>{
        'site_id': siteId,
        'reporter_id': reporterId,
        'category': category.value,
        'tier': tier.value,
        'broadcast_radius_m': broadcastRadiusMeters,
        if (tier == SosTier.massal)
          'broadcast_to_residents_at': now.toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
        'address_note': addressNote.trim(),
        'note': note.trim(),
        'status': SosStatus.open.value,
      });

      final created = DtoMappers.sosEventFromMap(row);
      _lastTriggeredAtByKey[debounceKey] = now;

      // Best-effort immediate FCM dispatch; DB row and Realtime are already committed.
      try {
        await _remote.invokeDispatchSosAlert(sosId: created.id);
      } catch (_) {
        // Non-fatal: Realtime notifies open apps and escalate-stale-sos covers SLA retries.
      }

      return created;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<SosEvent> triggerNearbySos({
    required double latitude,
    required double longitude,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    String addressNote = '',
    String note = '',
  }) async {
    final reporterId = _requireUserId();
    _validateCoordinates(latitude: latitude, longitude: longitude);

    final now = _clock().toUtc();
    final nearbyKey = 'nearby:$reporterId';
    final previousTrigger = _lastTriggeredAtByKey[nearbyKey];
    if (previousTrigger != null && now.difference(previousTrigger) < sosCooldown) {
      throw const ConflictFailure(
        message:
            'Sinyal SOS aktif sudah terkirim. Tunggu 30 detik sebelum mengirim ulang.',
        code: 'SOS_COOLDOWN_ACTIVE',
      );
    }

    try {
      final row = await _remote.rpcTriggerNearbySos(
        latitude: latitude,
        longitude: longitude,
        category: category.value,
        tier: tier.value,
        addressNote: addressNote.trim(),
        note: note.trim(),
      );

      final created = DtoMappers.sosEventFromMap(row);
      _lastTriggeredAtByKey[nearbyKey] = now;
      _lastTriggeredAtByKey['${created.siteId}:$reporterId'] = now;

      try {
        await _remote.invokeDispatchSosAlert(sosId: created.id);
      } catch (_) {
        // Non-fatal: DB row and Realtime are already committed.
      }

      return created;
    } catch (error, stackTrace) {
      if (_isNoNearbySiteError(error)) {
        throw ValidationFailure(
          message:
              'Tidak ditemukan wilayah ronda aktif dalam radius 1 km dari lokasi Anda. Segera hubungi layanan darurat 110 (Polisi) atau 112.',
          code: 'NO_NEARBY_SITE_110_112',
          cause: error,
          stackTrace: stackTrace,
        );
      }
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<SosEvent> broadcastSosToResidents({
    required String sosId,
    int radiusMeters = 200,
  }) async {
    _requireUserId();
    final trimmedId = sosId.trim();
    if (trimmedId.isEmpty) {
      throw const ValidationFailure(
        message: 'ID kejadian SOS wajib diisi.',
        code: 'SOS_ID_REQUIRED',
      );
    }
    _validateBroadcastRadius(radiusMeters);

    try {
      final row = await _remote.rpcBroadcastSosToResidents(
        sosId: trimmedId,
        radiusMeters: radiusMeters,
      );
      final updated = DtoMappers.sosEventFromMap(row);

      try {
        await _remote.invokeDispatchSosAlert(
          sosId: updated.id,
          isEscalation: true,
        );
      } catch (_) {
        // Non-fatal: DB broadcast state and Realtime are already committed.
      }

      return updated;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Stream<List<SosEvent>> watchActiveSos(String siteId) {
    return _watchEnriched(siteId: siteId, activeOnly: true, limit: 25);
  }

  @override
  Stream<List<SosEvent>> watchSosHistory(
    String siteId, {
    int limit = 50,
  }) {
    return _watchEnriched(siteId: siteId, activeOnly: false, limit: limit);
  }

  Stream<List<SosEvent>> _watchEnriched({
    required String siteId,
    required bool activeOnly,
    required int limit,
  }) {
    return _remote
        .watchSosRows(siteId: siteId, activeOnly: activeOnly, limit: limit)
        .asyncMap((rows) async {
      try {
        final userIds = <String>{};
        for (final row in rows) {
          final reporter = row['reporter_id'] as String?;
          final responder = row['responder_id'] as String?;
          if (reporter != null && reporter.isNotEmpty) {
            userIds.add(reporter);
          }
          if (responder != null && responder.isNotEmpty) {
            userIds.add(responder);
          }
        }
        final names = await _fetchProfileNames(userIds.toList());
        return rows.map((row) {
          final enriched = Map<String, dynamic>.from(row)
            ..['reporter_name'] = names[row['reporter_id']]
            ..['responder_name'] = names[row['responder_id']];
          return DtoMappers.sosEventFromMap(enriched);
        }).toList(growable: false);
      } catch (error, stackTrace) {
        throw mapSupabaseError(error, stackTrace);
      }
    });
  }

  @override
  Future<SosEvent> acknowledgeSos(String sosId) async {
    final responderId = _requireUserId();
    try {
      final row = await _remote.updateSosRow(
        sosId: sosId,
        updates: <String, dynamic>{
          'status': SosStatus.acknowledged.value,
          'responder_id': responderId,
          'acknowledged_at': _clock().toUtc().toIso8601String(),
        },
      );
      final updated = DtoMappers.sosEventFromMap(row);

      try {
        await _remote.invokeDispatchSosAlert(sosId: updated.id);
      } catch (_) {
        // Non-fatal: DB status update and Realtime are already committed.
      }

      return updated;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<SosEvent> markOnScene(String sosId) async {
    final responderId = _requireUserId();
    try {
      final row = await _remote.updateSosRow(
        sosId: sosId,
        updates: <String, dynamic>{
          'status': SosStatus.onScene.value,
          'responder_id': responderId,
          'on_scene_at': _clock().toUtc().toIso8601String(),
        },
      );
      final updated = DtoMappers.sosEventFromMap(row);

      try {
        await _remote.invokeDispatchSosAlert(sosId: updated.id);
      } catch (_) {
        // Non-fatal: DB status update and Realtime are already committed.
      }

      return updated;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<SosEvent> resolveSos({
    required String sosId,
    required String resolutionNote,
    String? localPhotoPath,
    Uint8List? resolutionPhotoBytes,
  }) async {
    final responderId = _requireUserId();
    final trimmedSosId = sosId.trim();
    final trimmedNote = resolutionNote.trim();
    if (trimmedNote.length < 3) {
      throw const ValidationFailure(
        message: 'Catatan penyelesaian SOS minimal 3 karakter.',
        code: 'SOS_RESOLUTION_NOTE_TOO_SHORT',
      );
    }
    if (resolutionPhotoBytes != null && resolutionPhotoBytes.isEmpty) {
      throw const ValidationFailure(
        message: 'Data foto bukti penyelesaian SOS tidak boleh kosong.',
        code: 'SOS_RESOLUTION_PHOTO_EMPTY',
      );
    }

    final hasBytes =
        resolutionPhotoBytes != null && resolutionPhotoBytes.isNotEmpty;
    final trimmedLocalPath = localPhotoPath?.trim();
    final hasLocalPath =
        trimmedLocalPath != null && trimmedLocalPath.isNotEmpty;

    try {
      String? remotePhotoPath;
      if (hasBytes || hasLocalPath) {
        final existing = await _remote.fetchSosRowById(trimmedSosId);
        if (existing == null) {
          throw const NotFoundFailure(
            message: 'Data kejadian SOS tidak ditemukan.',
            code: 'SOS_NOT_FOUND',
          );
        }
        final siteId = existing['site_id'] as String;
        final bytes = hasBytes
            ? resolutionPhotoBytes
            : await _photoReader(trimmedLocalPath!);
        remotePhotoPath = '$siteId/sos/$responderId/resolved_$trimmedSosId.jpg';
        await _remote.uploadSosResolutionPhoto(
          storagePath: remotePhotoPath,
          bytes: bytes,
        );
      }

      final row = await _remote.updateSosRow(
        sosId: trimmedSosId,
        updates: <String, dynamic>{
          'status': SosStatus.resolved.value,
          'responder_id': responderId,
          'resolved_at': _clock().toUtc().toIso8601String(),
          'resolution_note': trimmedNote,
          'resolution_photo_path': ?remotePhotoPath,
        },
      );
      final updated = DtoMappers.sosEventFromMap(row);

      try {
        await _remote.invokeDispatchSosAlert(sosId: updated.id);
      } catch (_) {
        // Non-fatal: DB resolution and Realtime are already committed.
      }

      return updated;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) async {
    final normalizedPath = storagePath.trim();
    if (normalizedPath.isEmpty) {
      throw const ValidationFailure(
        message: 'Path foto bukti SOS tidak valid.',
        code: 'INVALID_STORAGE_PATH',
      );
    }

    try {
      final seconds = expiresInSeconds.clamp(60, 86400);
      return await _remote.createEvidenceSignedUrl(
        storagePath: normalizedPath,
        expiresInSeconds: seconds,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<SosEvent> cancelFalseAlarm({
    required String sosId,
    required String cancelReason,
  }) async {
    final userId = _requireUserId();
    final trimmedReason = cancelReason.trim();
    if (trimmedReason.length < 3) {
      throw const ValidationFailure(
        message: 'Alasan pembatalan SOS minimal 3 karakter.',
        code: 'SOS_CANCEL_REASON_TOO_SHORT',
      );
    }

    try {
      final row = await _remote.updateSosRow(
        sosId: sosId,
        updates: <String, dynamic>{
          'status': SosStatus.cancelledFalseAlarm.value,
          'cancel_reason': trimmedReason,
          'resolved_at': _clock().toUtc().toIso8601String(),
        },
      );
      final updated = DtoMappers.sosEventFromMap(row);
      _lastTriggeredAtByKey.remove('${updated.siteId}:$userId');
      _lastTriggeredAtByKey.remove('nearby:$userId');

      try {
        await _remote.invokeDispatchSosAlert(sosId: updated.id);
      } catch (_) {
        // Non-fatal: DB cancellation and Realtime are already committed.
      }

      return updated;
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<void> registerDeviceFcmToken({
    required String fcmToken,
    required DevicePlatform platform,
  }) async {
    _requireUserId();
    final trimmedToken = fcmToken.trim();
    if (trimmedToken.isEmpty) {
      throw const ValidationFailure(
        message: 'Token FCM perangkat tidak valid.',
        code: 'FCM_TOKEN_EMPTY',
      );
    }

    try {
      await _remote.rpcRegisterMyDeviceToken(
        fcmToken: trimmedToken,
        platform: platform.value,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<void> removeDeviceFcmToken(String fcmToken) async {
    final userId = _remote.currentUserId;
    final trimmedToken = fcmToken.trim();
    if (userId == null || userId.isEmpty || trimmedToken.isEmpty) {
      return;
    }

    try {
      await _remote.rpcUnregisterMyDeviceToken(
        fcmToken: trimmedToken,
      );
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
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

  String _requireUserId() {
    final userId = _remote.currentUserId;
    if (userId == null || userId.isEmpty) {
      throw const AuthFailure(
        message: 'Silakan masuk terlebih dahulu untuk mengakses fitur SOS.',
        code: 'AUTH_REQUIRED',
      );
    }
    return userId;
  }

  static void _validateBroadcastRadius(int radiusMeters) {
    if (radiusMeters < 50 || radiusMeters > 2000) {
      throw const ValidationFailure(
        message: 'Radius siaran SOS harus antara 50 hingga 2000 meter.',
        code: 'SOS_INVALID_RADIUS',
      );
    }
  }

  static bool _isNoNearbySiteError(Object error) {
    if (error is PostgrestException) {
      return error.message.contains('NO_NEARBY_SITE_110_112');
    }
    if (error is AppFailure) {
      return error.code == 'NO_NEARBY_SITE_110_112' ||
          error.message.contains('NO_NEARBY_SITE_110_112');
    }
    return false;
  }

  static void _validateCoordinates({
    required double latitude,
    required double longitude,
  }) {
    if (!latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180) {
      throw const ValidationFailure(
        message: 'Koordinat lokasi SOS tidak valid.',
        code: 'SOS_INVALID_COORDS',
      );
    }
  }
}
