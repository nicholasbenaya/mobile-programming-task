import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/remote/dto_mappers.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/repositories/report_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Remote data source abstraction for incident reports and privacy-scoped empty house watches.
abstract interface class ReportRemoteDataSource {
  String? get currentUserId;

  Stream<List<Map<String, dynamic>>> watchIncidentReportRows({
    required String siteId,
    required IncidentReportFilter filter,
  });

  Future<void> uploadIncidentPhoto({
    required String storagePath,
    required Uint8List bytes,
  });

  Future<Map<String, dynamic>> upsertIncidentReportRow(
    Map<String, dynamic> payload,
  );

  Future<Map<String, dynamic>?> fetchIncidentReportRowById(String reportId);

  Future<Map<String, dynamic>> updateIncidentReportRow({
    required String reportId,
    required Map<String, dynamic> updates,
  });

  Future<String> createEvidenceSignedUrl({
    required String storagePath,
    required int expiresInSeconds,
  });

  Future<SiteRole?> fetchCallerSiteRole(String siteId);

  Stream<List<Map<String, dynamic>>> watchEmptyHouseRows(String siteId);

  Future<Map<String, dynamic>> insertEmptyHouseRow(
    Map<String, dynamic> payload,
  );

  Future<Map<String, dynamic>> updateEmptyHouseRow({
    required String watchId,
    required Map<String, dynamic> updates,
  });

  Future<Map<String, dynamic>> rpcReviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    required String note,
  });

  Stream<List<Map<String, dynamic>>> watchEmptyHouseCheckinRows(String watchId);

  Future<List<Map<String, dynamic>>> fetchProfilesByIds(List<String> userIds);
}

class _SupabaseReportRemoteDataSource implements ReportRemoteDataSource {
  const _SupabaseReportRemoteDataSource(this._client);

  static int _channelCounter = 0;

  final SupabaseClient _client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Stream<List<Map<String, dynamic>>> watchIncidentReportRows({
    required String siteId,
    required IncidentReportFilter filter,
  }) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    RealtimeChannel? channel;

    Future<void> emitLatest() async {
      try {
        var query = _client
            .from('incident_reports_feed')
            .select()
            .eq('site_id', siteId);
        if (filter.status != null) {
          query = query.eq('status', filter.status!.value);
        }
        if (filter.category != null) {
          query = query.eq('category', filter.category!.value);
        }
        final rows = await query.order('created_at', ascending: false);
        if (!controller.isClosed) {
          controller.add(List<Map<String, dynamic>>.from(rows));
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
            .channel('incident_reports:$siteId:${++_channelCounter}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'incident_reports',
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

  @override
  Future<void> uploadIncidentPhoto({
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
  Future<Map<String, dynamic>> upsertIncidentReportRow(
    Map<String, dynamic> payload,
  ) {
    return _client
        .from('incident_reports')
        .upsert(payload, onConflict: 'client_event_id')
        .select()
        .single();
  }

  @override
  Future<Map<String, dynamic>?> fetchIncidentReportRowById(String reportId) {
    return _client
        .from('incident_reports')
        .select()
        .eq('id', reportId)
        .maybeSingle();
  }

  @override
  Future<Map<String, dynamic>> updateIncidentReportRow({
    required String reportId,
    required Map<String, dynamic> updates,
  }) {
    return _client
        .from('incident_reports')
        .update(updates)
        .eq('id', reportId)
        .select()
        .single();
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
  Future<SiteRole?> fetchCallerSiteRole(String siteId) async {
    final userId = currentUserId;
    if (userId == null || userId.isEmpty) {
      return null;
    }
    final row = await _client
        .from('site_memberships')
        .select('role')
        .eq('site_id', siteId)
        .eq('user_id', userId)
        .eq('status', 'active')
        .maybeSingle();
    final rawRole = row?['role'] as String?;
    return rawRole != null && rawRole.isNotEmpty
        ? SiteRole.fromValue(rawRole)
        : null;
  }

  @override
  Stream<List<Map<String, dynamic>>> watchEmptyHouseRows(String siteId) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    RealtimeChannel? channel;

    Future<void> emitLatest() async {
      try {
        final rows = await _client
            .from('empty_house_watches')
            .select()
            .eq('site_id', siteId)
            .order('start_date', ascending: true)
            .order('created_at', ascending: false);
        if (!controller.isClosed) {
          controller.add(List<Map<String, dynamic>>.from(rows));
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
            .channel('empty_house_watches:$siteId:${++_channelCounter}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'empty_house_watches',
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

  @override
  Future<Map<String, dynamic>> insertEmptyHouseRow(
    Map<String, dynamic> payload,
  ) {
    return _client
        .from('empty_house_watches')
        .insert(payload)
        .select()
        .single();
  }

  @override
  Future<Map<String, dynamic>> updateEmptyHouseRow({
    required String watchId,
    required Map<String, dynamic> updates,
  }) {
    return _client
        .from('empty_house_watches')
        .update(updates)
        .eq('id', watchId)
        .select()
        .single();
  }

  @override
  Future<Map<String, dynamic>> rpcReviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    required String note,
  }) async {
    final result = await _client.rpc(
      'review_empty_house_watch',
      params: <String, dynamic>{
        'p_watch_id': watchId,
        'p_approve': approve,
        'p_note': note,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Stream<List<Map<String, dynamic>>> watchEmptyHouseCheckinRows(String watchId) {
    late final StreamController<List<Map<String, dynamic>>> controller;
    RealtimeChannel? channel;

    Future<void> emitLatest() async {
      try {
        final rows = await _client
            .from('patrol_checkins')
            .select(
              '*, checkpoints(code, name), empty_house_watches(house_label), officer:profiles!patrol_checkins_officer_id_fkey(full_name)',
            )
            .eq('empty_house_watch_id', watchId)
            .order('captured_at_client', ascending: false);
        if (!controller.isClosed) {
          controller.add(List<Map<String, dynamic>>.from(rows));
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
            .channel('empty_house_checkins:$watchId:${++_channelCounter}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'patrol_checkins',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'empty_house_watch_id',
                value: watchId,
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
}

/// Offline-capable [ReportRepository] for non-SOS incident reports and RLS-scoped empty house watches.
class SupabaseReportRepository implements ReportRepository {
  SupabaseReportRepository({
    required SupabaseClient client,
    OfflineQueueStore? queueStore,
    ConnectivityMonitor? connectivityMonitor,
    LocalPhotoReader? photoReader,
    LocalPhotoDeleter? photoDeleter,
    DateTime Function()? clock,
    Uuid? uuid,
  }) : this.withDataSource(
          remoteDataSource: _SupabaseReportRemoteDataSource(client),
          queueStore: queueStore,
          connectivityMonitor: connectivityMonitor,
          photoReader: photoReader,
          photoDeleter: photoDeleter,
          clock: clock,
          uuid: uuid,
        );

  SupabaseReportRepository.withDataSource({
    required ReportRemoteDataSource remoteDataSource,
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

  static const String anonymousReporterLabel = 'Warga (Anonim)';
  static const String _maskedReporterId =
      '00000000-0000-0000-0000-000000000000';

  final ReportRemoteDataSource _remote;
  final OfflineQueueStore? _queueStore;
  final ConnectivityMonitor _connectivityMonitor;
  final LocalPhotoReader _photoReader;
  final LocalPhotoDeleter _photoDeleter;
  final DateTime Function() _clock;
  final Uuid _uuid;
  final Map<String, bool> _offlineAnonymousByEventId = <String, bool>{};

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  static Future<Uint8List> _defaultReadPhoto(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const StorageFailure(
        message: 'Foto lampiran laporan tidak ditemukan di perangkat.',
        code: 'REPORT_PHOTO_MISSING',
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
      // Best-effort cleanup after server confirmation.
    }
  }

  @override
  Stream<List<IncidentReport>> watchIncidentReports({
    required String siteId,
    IncidentReportFilter filter = const IncidentReportFilter(),
  }) {
    return _remote
        .watchIncidentReportRows(siteId: siteId, filter: filter)
        .asyncMap((rows) async {
      try {
        final callerRole = await _remote.fetchCallerSiteRole(siteId);
        final isCallerStaff = callerRole != null && callerRole.isStaff;
        final callerId = _remote.currentUserId;

        final userIds = <String>{};
        for (final row in rows) {
          final isAnonymous = row['is_anonymous'] == true;
          final reporter = row['reporter_id'] as String?;
          final handler = row['handled_by'] as String?;
          final shouldMaskReporter = isAnonymous && !isCallerStaff;
          if (!shouldMaskReporter &&
              reporter != null &&
              reporter.isNotEmpty &&
              reporter != _maskedReporterId &&
              row['reporter_name'] == null) {
            userIds.add(reporter);
          }
          if (handler != null &&
              handler.isNotEmpty &&
              row['handled_by_name'] == null) {
            userIds.add(handler);
          }
        }
        final names = await _fetchProfileNames(userIds.toList(growable: false));
        return rows.map((row) {
          final enriched = Map<String, dynamic>.from(row);
          final isAnonymous = row['is_anonymous'] == true;
          final rawReporterId = row['reporter_id'] as String?;

          if (isAnonymous && !isCallerStaff) {
            enriched['reporter_name'] = anonymousReporterLabel;
            if (rawReporterId != null && rawReporterId != callerId) {
              enriched['reporter_id'] = _maskedReporterId;
            }
          } else {
            enriched['reporter_name'] =
                (row['reporter_name'] as String?) ?? names[rawReporterId];
          }
          enriched['handled_by_name'] =
              (row['handled_by_name'] as String?) ?? names[row['handled_by']];
          return DtoMappers.incidentReportFromMap(enriched);
        }).toList(growable: false);
      } catch (error, stackTrace) {
        throw mapSupabaseError(error, stackTrace);
      }
    });
  }

  @override
  Future<IncidentReport> submitIncidentReport({
    required String siteId,
    required IncidentCategory category,
    required String title,
    required String description,
    required String localPhotoPath,
    required double latitude,
    required double longitude,
    bool isAnonymous = false,
    String? clientEventId,
  }) async {
    final reporterId = _requireUserId();
    final trimmedTitle = title.trim();
    final trimmedDesc = description.trim();
    final trimmedPhoto = localPhotoPath.trim();

    if (trimmedTitle.length < 3) {
      throw const ValidationFailure(
        message: 'Judul laporan minimal 3 karakter.',
        code: 'REPORT_INVALID_TITLE',
      );
    }
    if (trimmedDesc.length < 5) {
      throw const ValidationFailure(
        message: 'Deskripsi laporan minimal 5 karakter.',
        code: 'REPORT_INVALID_DESCRIPTION',
      );
    }
    if (trimmedPhoto.isEmpty) {
      throw const ValidationFailure(
        message: 'Foto bukti laporan wajib dilampirkan.',
        code: 'REPORT_PHOTO_REQUIRED',
      );
    }
    _validateCoordinates(latitude: latitude, longitude: longitude);

    final eventId =
        (clientEventId != null && clientEventId.trim().isNotEmpty)
            ? clientEventId.trim()
            : _uuid.v4();
    final isOnline = await _connectivityMonitor.isOnline();

    if (!isOnline && _queueStore != null) {
      return _enqueueOfflineReport(
        clientEventId: eventId,
        siteId: siteId,
        reporterId: reporterId,
        category: category,
        title: trimmedTitle,
        description: trimmedDesc,
        localPhotoPath: trimmedPhoto,
        latitude: latitude,
        longitude: longitude,
        isAnonymous: isAnonymous,
      );
    }

    try {
      final bytes = await _photoReader(trimmedPhoto);
      final storagePath = '$siteId/incidents/$reporterId/$eventId.jpg';
      await _remote.uploadIncidentPhoto(
        storagePath: storagePath,
        bytes: bytes,
      );

      final row = await _remote.upsertIncidentReportRow(<String, dynamic>{
        'client_event_id': eventId,
        'site_id': siteId,
        'reporter_id': reporterId,
        'category': category.value,
        'title': trimmedTitle,
        'description': trimmedDesc,
        'photo_path': storagePath,
        'latitude': latitude,
        'longitude': longitude,
        'is_anonymous': isAnonymous,
        'status': IncidentStatus.open.value,
      });

      await _photoDeleter(trimmedPhoto);
      return DtoMappers.incidentReportFromMap(row);
    } catch (error, stackTrace) {
      final failure = mapSupabaseError(error, stackTrace);
      if (failure is NetworkFailure && _queueStore != null) {
        return _enqueueOfflineReport(
          clientEventId: eventId,
          siteId: siteId,
          reporterId: reporterId,
          category: category,
          title: trimmedTitle,
          description: trimmedDesc,
          localPhotoPath: trimmedPhoto,
          latitude: latitude,
          longitude: longitude,
          isAnonymous: isAnonymous,
          lastError: failure.message,
        );
      }
      throw failure;
    }
  }

  /// Flushes locally queued non-SOS incident reports once connectivity returns.
  Future<int> flushOfflineReports({String? siteId}) async {
    final store = _queueStore;
    if (store == null) {
      return 0;
    }
    final pending = await store.fetchPendingReports(siteId: siteId);
    var synced = 0;

    for (final item in pending) {
      try {
        final bytes = await _photoReader(item.localPhotoPath);
        final storagePath =
            '${item.siteId}/incidents/${item.reporterId}/${item.clientEventId}.jpg';
        await _remote.uploadIncidentPhoto(
          storagePath: storagePath,
          bytes: bytes,
        );

        await _remote.upsertIncidentReportRow(<String, dynamic>{
          'client_event_id': item.clientEventId,
          'site_id': item.siteId,
          'reporter_id': item.reporterId,
          'category': item.category.value,
          'title': item.title,
          'description': item.description,
          'photo_path': storagePath,
          'latitude': item.latitude,
          'longitude': item.longitude,
          'is_anonymous':
              _offlineAnonymousByEventId[item.clientEventId] ?? false,
          'status': IncidentStatus.open.value,
        });

        await store.deleteReport(item.clientEventId);
        _offlineAnonymousByEventId.remove(item.clientEventId);
        await _photoDeleter(item.localPhotoPath);
        synced++;
      } catch (_) {
        // Keep failed report queued for the next sync cycle.
      }
    }
    return synced;
  }

  @override
  Future<IncidentReport> updateReportStatus({
    required String reportId,
    required IncidentStatus status,
    String? siteId,
    String? resolutionNote,
    Uint8List? resolutionPhotoBytes,
    String? localResolutionPhotoPath,
  }) async {
    final handlerId = _requireUserId();
    final trimmedReportId = reportId.trim();
    if (trimmedReportId.isEmpty) {
      throw const ValidationFailure(
        message: 'ID laporan wajib diisi.',
        code: 'REPORT_ID_REQUIRED',
      );
    }
    if (resolutionPhotoBytes != null && resolutionPhotoBytes.isEmpty) {
      throw const ValidationFailure(
        message: 'Data foto bukti penyelesaian tidak boleh kosong.',
        code: 'REPORT_RESOLUTION_PHOTO_EMPTY',
      );
    }

    final trimmedNote = resolutionNote?.trim();
    final trimmedLocalPath = localResolutionPhotoPath?.trim();
    final hasBytes =
        resolutionPhotoBytes != null && resolutionPhotoBytes.isNotEmpty;
    final hasLocalPath =
        trimmedLocalPath != null && trimmedLocalPath.isNotEmpty;
    final now = _clock().toUtc();

    try {
      String? remoteResolutionPhotoPath;
      if (hasBytes || hasLocalPath) {
        var resolvedSiteId = siteId?.trim();
        if (resolvedSiteId == null || resolvedSiteId.isEmpty) {
          final existing =
              await _remote.fetchIncidentReportRowById(trimmedReportId);
          if (existing == null) {
            throw const NotFoundFailure(
              message: 'Data laporan lingkungan tidak ditemukan.',
              code: 'REPORT_NOT_FOUND',
            );
          }
          resolvedSiteId = (existing['site_id'] as String?)?.trim();
        }
        if (resolvedSiteId == null || resolvedSiteId.isEmpty) {
          throw const ValidationFailure(
            message: 'Wilayah laporan tidak valid untuk unggah foto bukti.',
            code: 'REPORT_SITE_REQUIRED',
          );
        }

        final bytes = hasBytes
            ? resolutionPhotoBytes
            : await _photoReader(trimmedLocalPath!);
        remoteResolutionPhotoPath =
            '$resolvedSiteId/incidents/$handlerId/resolution_${trimmedReportId}_${now.millisecondsSinceEpoch}.jpg';
        await _remote.uploadIncidentPhoto(
          storagePath: remoteResolutionPhotoPath,
          bytes: bytes,
        );
      }

      final row = await _remote.updateIncidentReportRow(
        reportId: trimmedReportId,
        updates: <String, dynamic>{
          'status': status.value,
          'handled_by': handlerId,
          'resolution_note': ?trimmedNote,
          'resolution_photo_path': ?remoteResolutionPhotoPath,
          'resolved_at': status == IncidentStatus.resolved
              ? now.toIso8601String()
              : null,
        },
      );
      return DtoMappers.incidentReportFromMap(row);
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
        message: 'Path foto bukti laporan tidak valid.',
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
  Stream<List<EmptyHouseWatch>> watchEmptyHouseWatches(String siteId) {
    return _remote.watchEmptyHouseRows(siteId).asyncMap((rows) async {
      try {
        final userIds = <String>{};
        for (final row in rows) {
          final residentId = row['resident_id'] as String?;
          final approvedBy = row['approved_by'] as String?;
          if (residentId != null && residentId.isNotEmpty) {
            userIds.add(residentId);
          }
          if (approvedBy != null && approvedBy.isNotEmpty) {
            userIds.add(approvedBy);
          }
        }
        final names = await _fetchProfileNames(userIds.toList(growable: false));
        return rows.map((row) {
          final enriched = Map<String, dynamic>.from(row)
            ..['resident_name'] = names[row['resident_id']]
            ..['approved_by_name'] = names[row['approved_by']];
          return DtoMappers.emptyHouseWatchFromMap(enriched);
        }).toList(growable: false);
      } catch (error, stackTrace) {
        throw mapSupabaseError(error, stackTrace);
      }
    });
  }

  @override
  Future<EmptyHouseWatch> createEmptyHouseWatch({
    required String siteId,
    required String houseLabel,
    required double latitude,
    required double longitude,
    required DateTime startDate,
    required DateTime endDate,
    required String emergencyContact,
    String notes = '',
  }) async {
    final residentId = _requireUserId();
    final trimmedLabel = houseLabel.trim();
    final trimmedContact = emergencyContact.trim();

    if (trimmedLabel.length < 2) {
      throw const ValidationFailure(
        message: 'Label rumah atau blok minimal 2 karakter.',
        code: 'EMPTY_HOUSE_INVALID_LABEL',
      );
    }
    if (trimmedContact.length < 6) {
      throw const ValidationFailure(
        message: 'Nomor kontak darurat minimal 6 digit.',
        code: 'EMPTY_HOUSE_INVALID_CONTACT',
      );
    }
    _validateCoordinates(latitude: latitude, longitude: longitude);

    final normStart = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final normEnd = DateTime.utc(endDate.year, endDate.month, endDate.day);
    if (normEnd.isBefore(normStart)) {
      throw const ValidationFailure(
        message: 'Tanggal selesai harus sama atau setelah tanggal mulai.',
        code: 'EMPTY_HOUSE_INVALID_DATES',
      );
    }

    try {
      final row = await _remote.insertEmptyHouseRow(<String, dynamic>{
        'site_id': siteId,
        'resident_id': residentId,
        'house_label': trimmedLabel,
        'latitude': latitude,
        'longitude': longitude,
        'start_date': _formatIsoDate(normStart),
        'end_date': _formatIsoDate(normEnd),
        'emergency_contact': trimmedContact,
        'notes': notes.trim(),
        'status': EmptyHouseStatus.pendingApproval.value,
      });
      return DtoMappers.emptyHouseWatchFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<EmptyHouseWatch> markResidentReturned(String watchId) async {
    _requireUserId();
    try {
      final row = await _remote.updateEmptyHouseRow(
        watchId: watchId,
        updates: <String, dynamic>{'status': EmptyHouseStatus.returned.value},
      );
      return DtoMappers.emptyHouseWatchFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<EmptyHouseWatch> cancelEmptyHouseWatch(String watchId) async {
    _requireUserId();
    try {
      final row = await _remote.updateEmptyHouseRow(
        watchId: watchId,
        updates: <String, dynamic>{'status': EmptyHouseStatus.cancelled.value},
      );
      return DtoMappers.emptyHouseWatchFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  @override
  Future<EmptyHouseWatch> reviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    String note = '',
  }) async {
    _requireUserId();
    final trimmedId = watchId.trim();
    if (trimmedId.isEmpty) {
      throw const ValidationFailure(
        message: 'ID pengajuan rumah kosong wajib diisi.',
        code: 'EMPTY_HOUSE_ID_REQUIRED',
      );
    }

    try {
      final row = await _remote.rpcReviewEmptyHouseWatch(
        watchId: trimmedId,
        approve: approve,
        note: note.trim(),
      );
      return DtoMappers.emptyHouseWatchFromMap(row);
    } catch (error, stackTrace) {
      throw mapSupabaseError(error, stackTrace);
    }
  }

  /// Convenience alias for [reviewEmptyHouseWatch] backed by `review_empty_house_watch` RPC.
  Future<EmptyHouseWatch> approveEmptyHouseWatch({
    required String watchId,
    required bool approve,
    String note = '',
  }) {
    return reviewEmptyHouseWatch(
      watchId: watchId,
      approve: approve,
      note: note,
    );
  }

  /// Streams patrol check-in logs recorded against an approved empty-house watch.
  Stream<List<PatrolCheckin>> watchEmptyHouseCheckins(String watchId) {
    final trimmedId = watchId.trim();
    if (trimmedId.isEmpty) {
      return Stream<List<PatrolCheckin>>.error(
        const ValidationFailure(
          message: 'ID pantauan rumah kosong wajib diisi.',
          code: 'EMPTY_HOUSE_ID_REQUIRED',
        ),
      );
    }

    return _remote.watchEmptyHouseCheckinRows(trimmedId).asyncMap((rows) async {
      try {
        final missingOfficerIds = <String>{
          for (final row in rows)
            if (row['officer_id'] is String &&
                (row['officer_id'] as String).isNotEmpty &&
                row['officer'] == null &&
                row['profiles'] == null)
              row['officer_id'] as String,
        };
        final names = await _fetchProfileNames(
          missingOfficerIds.toList(growable: false),
        );
        return rows.map((row) {
          final enriched = Map<String, dynamic>.from(row);
          final officerId = row['officer_id'] as String?;
          if (officerId != null &&
              names.containsKey(officerId) &&
              enriched['officer'] == null &&
              enriched['profiles'] == null) {
            enriched['officer'] = <String, dynamic>{
              'full_name': names[officerId],
            };
          }
          return DtoMappers.patrolCheckinFromMap(enriched);
        }).toList(growable: false);
      } catch (error, stackTrace) {
        throw mapSupabaseError(error, stackTrace);
      }
    });
  }

  Future<IncidentReport> _enqueueOfflineReport({
    required String clientEventId,
    required String siteId,
    required String reporterId,
    required IncidentCategory category,
    required String title,
    required String description,
    required String localPhotoPath,
    required double latitude,
    required double longitude,
    bool isAnonymous = false,
    String? lastError,
  }) async {
    final now = _clock().toUtc();
    _offlineAnonymousByEventId[clientEventId] = isAnonymous;
    await _queueStore!.enqueueReport(
      QueuedReportRecord(
        clientEventId: clientEventId,
        siteId: siteId,
        reporterId: reporterId,
        category: category,
        title: title,
        description: description,
        localPhotoPath: localPhotoPath,
        latitude: latitude,
        longitude: longitude,
        syncState: OfflineSyncState.pending,
        retryCount: 0,
        lastError: lastError,
        createdAt: now,
      ),
    );

    return IncidentReport(
      id: clientEventId,
      clientEventId: clientEventId,
      siteId: siteId,
      reporterId: reporterId,
      category: category,
      title: title,
      description: description,
      photoPath: localPhotoPath,
      latitude: latitude,
      longitude: longitude,
      isAnonymous: isAnonymous,
      status: IncidentStatus.open,
      createdAt: now,
      updatedAt: now,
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

  String _requireUserId() {
    final userId = _remote.currentUserId;
    if (userId == null || userId.isEmpty) {
      throw const AuthFailure(
        message: 'Silakan masuk terlebih dahulu untuk mengakses laporan.',
        code: 'AUTH_REQUIRED',
      );
    }
    return userId;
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
        message: 'Koordinat lokasi laporan tidak valid.',
        code: 'REPORT_INVALID_COORDS',
      );
    }
  }

  static String _formatIsoDate(DateTime date) {
    final yyyy = date.year.toString().padLeft(4, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd';
  }
}
