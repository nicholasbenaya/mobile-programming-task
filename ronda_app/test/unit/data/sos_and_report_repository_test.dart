import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/repositories/supabase_report_repository.dart';
import 'package:ronda_app/data/repositories/supabase_sos_repository.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeConnectivity implements ConnectivityMonitor {
  bool online = true;

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> watchOnlineChanges() => const Stream<bool>.empty();
}

class _InMemoryReportQueue implements OfflineQueueStore {
  final Map<String, QueuedReportRecord> reports =
      <String, QueuedReportRecord>{};

  @override
  Future<void> enqueueReport(QueuedReportRecord record) async {
    reports[record.clientEventId] = record;
  }

  @override
  Future<List<QueuedReportRecord>> fetchPendingReports({String? siteId}) async {
    return reports.values
        .where((r) => siteId == null || r.siteId == siteId)
        .toList();
  }

  @override
  Future<void> deleteReport(String clientEventId) async {
    reports.remove(clientEventId);
  }

  @override
  Future<int> countPendingCheckins(String siteId) async => 0;
  @override
  Future<void> deleteCheckin(String clientEventId) async {}
  @override
  Future<void> deleteHandover(String clientEventId) async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> enqueueCheckin(QueuedCheckinRecord record) async {}
  @override
  Future<void> enqueueHandover(QueuedHandoverRecord record) async {}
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
  Future<List<QueuedHandoverRecord>> fetchPendingHandovers({
    String? siteId,
  }) async =>
      const <QueuedHandoverRecord>[];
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

class _RecordingRealtimeChannel extends Fake implements RealtimeChannel {
  _RecordingRealtimeChannel(this.name);

  final String name;
  bool subscribed = false;
  bool removed = false;
  void Function(PostgresChangePayload payload)? postgresChangeCallback;

  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload payload) callback,
  }) {
    postgresChangeCallback = callback;
    return this;
  }

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus status, Object? error)? callback,
    Duration? timeout,
  ]) {
    subscribed = true;
    return this;
  }

  void emitChange() {
    postgresChangeCallback?.call(
      PostgresChangePayload(
        schema: 'public',
        table: 'sos_events',
        commitTimestamp: DateTime.utc(2026, 6, 10, 20, 0),
        eventType: PostgresChangeEvent.update,
        newRecord: const <String, dynamic>{},
        oldRecord: const <String, dynamic>{},
        errors: null,
      ),
    );
  }
}

class _RecordingSupabaseClient extends Fake implements SupabaseClient {
  final List<_RecordingRealtimeChannel> createdChannels =
      <_RecordingRealtimeChannel>[];
  final List<String> removedChannelNames = <String>[];

  @override
  RealtimeChannel channel(
    String name, {
    RealtimeChannelConfig opts = const RealtimeChannelConfig(),
  }) {
    final channel = _RecordingRealtimeChannel(name);
    createdChannels.add(channel);
    return channel;
  }

  @override
  Future<String> removeChannel(RealtimeChannel channel) async {
    if (channel is _RecordingRealtimeChannel) {
      channel.removed = true;
      removedChannelNames.add(channel.name);
    }
    return 'ok';
  }
}

class _FakeSosRemoteDataSource implements SosRemoteDataSource {
  String? userId = 'resident-1';
  Object? nextError;
  bool failEdgeDispatch = false;

  final List<String> dispatchedSosIds = <String>[];
  final List<({String sosId, bool isEscalation})> dispatchCalls =
      <({String sosId, bool isEscalation})>[];
  final List<String> uploadedResolutionPaths = <String>[];
  final List<({String storagePath, int expiresInSeconds})> signedUrlRequests =
      <({String storagePath, int expiresInSeconds})>[];
  Map<String, dynamic>? lastInsertedSosPayload;
  Map<String, dynamic>? lastNearbySosArgs;
  Map<String, dynamic>? lastBroadcastArgs;
  Map<String, dynamic>? lastDeviceTokenPayload;
  String? lastDeletedToken;
  final List<({String? userId, String fcmToken, String platform})>
      registerDeviceTokenCalls =
      <({String? userId, String fcmToken, String platform})>[];
  final List<({String? userId, String fcmToken})> unregisterDeviceTokenCalls =
      <({String? userId, String fcmToken})>[];
  final Map<String, ({String userId, String platform})> deviceTokenOwners =
      <String, ({String userId, String platform})>{};
  Map<String, dynamic>? lastSosUpdate;

  @override
  String? get currentUserId => userId;

  @override
  Future<Map<String, dynamic>> insertSosRow(Map<String, dynamic> payload) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastInsertedSosPayload = Map<String, dynamic>.from(payload);
    return <String, dynamic>{
      'id': 'sos-1',
      ...payload,
      'triggered_at': '2026-06-10T20:00:00Z',
    };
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
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastNearbySosArgs = <String, dynamic>{
      'p_lat': latitude,
      'p_lng': longitude,
      'p_category': category,
      'p_tier': tier,
      'p_address_note': addressNote,
      'p_note': note,
    };
    return <String, dynamic>{
      'id': 'sos-nearby-1',
      'site_id': 'site-nearest',
      'reporter_id': userId ?? 'resident-unregistered',
      'category': category,
      'tier': tier,
      'broadcast_radius_m': 200,
      'broadcast_to_residents_at':
          tier == 'massal' ? '2026-06-10T20:00:00Z' : null,
      'latitude': latitude,
      'longitude': longitude,
      'address_note': addressNote,
      'note': note,
      'status': 'open',
      'triggered_at': '2026-06-10T20:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>> rpcBroadcastSosToResidents({
    required String sosId,
    required int radiusMeters,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastBroadcastArgs = <String, dynamic>{
      'p_sos_id': sosId,
      'p_radius_m': radiusMeters,
    };
    return <String, dynamic>{
      'id': sosId,
      'site_id': 'site-1',
      'reporter_id': 'resident-1',
      'category': 'kebakaran',
      'tier': 'massal',
      'broadcast_radius_m': radiusMeters,
      'broadcast_to_residents_at': '2026-06-10T20:03:00Z',
      'escalated_at': '2026-06-10T20:03:00Z',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'address_note': 'Blok C-02',
      'note': '',
      'status': 'open',
      'triggered_at': '2026-06-10T20:00:00Z',
    };
  }

  @override
  Future<void> invokeDispatchSosAlert({
    required String sosId,
    bool isEscalation = false,
  }) async {
    if (failEdgeDispatch) {
      throw const FunctionException(status: 503, details: 'Temporary error');
    }
    dispatchedSosIds.add(sosId);
    dispatchCalls.add((sosId: sosId, isEscalation: isEscalation));
  }

  @override
  Stream<List<Map<String, dynamic>>> watchSosRows({
    required String siteId,
    required bool activeOnly,
    int limit = 50,
  }) {
    return Stream<List<Map<String, dynamic>>>.value(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'sos-1',
        'site_id': siteId,
        'reporter_id': 'resident-1',
        'responder_id': 'officer-1',
        'category': 'pencurian',
        'latitude': -7.2575,
        'longitude': 112.7521,
        'address_note': 'Blok A-10',
        'note': 'Orang tak dikenal di halaman',
        'status': 'acknowledged',
        'triggered_at': '2026-06-10T20:00:00Z',
        'acknowledged_at': '2026-06-10T20:00:45Z',
      },
    ]);
  }

  @override
  Future<Map<String, dynamic>?> fetchSosRowById(String sosId) async {
    return <String, dynamic>{
      'id': sosId,
      'site_id': 'site-1',
      'reporter_id': 'resident-1',
      'category': 'darurat',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'address_note': '',
      'note': '',
      'status': 'on_scene',
      'triggered_at': '2026-06-10T20:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>> updateSosRow({
    required String sosId,
    required Map<String, dynamic> updates,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastSosUpdate = updates;
    return <String, dynamic>{
      'id': sosId,
      'site_id': 'site-1',
      'reporter_id': 'resident-1',
      'category': 'darurat',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'address_note': '',
      'note': '',
      'status': updates['status'] ?? 'open',
      'triggered_at': '2026-06-10T20:00:00Z',
      'responder_id': updates['responder_id'],
      'acknowledged_at': updates['acknowledged_at'],
      'on_scene_at': updates['on_scene_at'],
      'resolved_at': updates['resolved_at'],
      'resolution_note': updates['resolution_note'],
      'resolution_photo_path': updates['resolution_photo_path'],
      'cancel_reason': updates['cancel_reason'],
    };
  }

  @override
  Future<void> uploadSosResolutionPhoto({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    uploadedResolutionPaths.add(storagePath);
  }

  @override
  Future<String> createEvidenceSignedUrl({
    required String storagePath,
    required int expiresInSeconds,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    signedUrlRequests.add(
      (storagePath: storagePath, expiresInSeconds: expiresInSeconds),
    );
    return 'https://signed.example.test/$storagePath?exp=$expiresInSeconds';
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{'id': 'resident-1', 'full_name': 'Siti Aminah'},
      <String, dynamic>{'id': 'officer-1', 'full_name': 'Pak Joko'},
    ];
  }

  @override
  Future<void> rpcRegisterMyDeviceToken({
    required String fcmToken,
    required String platform,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    registerDeviceTokenCalls.add((
      userId: userId,
      fcmToken: fcmToken,
      platform: platform,
    ));
    lastDeviceTokenPayload = <String, dynamic>{
      'p_fcm_token': fcmToken,
      'p_platform': platform,
    };
    if (userId != null && userId!.isNotEmpty) {
      deviceTokenOwners[fcmToken] = (userId: userId!, platform: platform);
    }
  }

  @override
  Future<void> rpcUnregisterMyDeviceToken({
    required String fcmToken,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    unregisterDeviceTokenCalls.add((
      userId: userId,
      fcmToken: fcmToken,
    ));
    lastDeletedToken = fcmToken;
    final owner = deviceTokenOwners[fcmToken];
    if (owner != null && owner.userId == userId) {
      deviceTokenOwners.remove(fcmToken);
    }
  }
}

class _FakeReportRemoteDataSource implements ReportRemoteDataSource {
  String? userId = 'resident-1';
  SiteRole? callerSiteRole = SiteRole.resident;
  Object? nextError;

  final List<String> uploadedIncidentPhotos = <String>[];
  final List<({String storagePath, int expiresInSeconds})> signedUrlRequests =
      <({String storagePath, int expiresInSeconds})>[];
  final List<Map<String, dynamic>> insertedReports = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> incidentReportFeedRows = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'rep-1',
      'site_id': 'site-1',
      'reporter_id': 'resident-1',
      'category': 'lampu_mati',
      'title': 'Lampu jalan mati',
      'description': 'Lampu pos 2 padam total.',
      'photo_path': 'site-1/incidents/resident-1/rep-1.jpg',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'status': 'open',
      'is_anonymous': false,
      'created_at': '2026-06-10T10:00:00Z',
      'updated_at': '2026-06-10T10:00:00Z',
    },
  ];
  List<Map<String, dynamic>> emptyHouseCheckinRows = <Map<String, dynamic>>[];
  Map<String, dynamic>? lastReportStatusUpdate;
  Map<String, dynamic>? lastEmptyHouseUpdate;
  Map<String, dynamic>? lastEmptyHouseReviewArgs;

  @override
  String? get currentUserId => userId;

  @override
  Future<SiteRole?> fetchCallerSiteRole(String siteId) async => callerSiteRole;

  @override
  Stream<List<Map<String, dynamic>>> watchIncidentReportRows({
    required String siteId,
    required IncidentReportFilter filter,
  }) {
    return Stream<List<Map<String, dynamic>>>.value(
      incidentReportFeedRows
          .map((row) => <String, dynamic>{...row, 'site_id': siteId})
          .toList(growable: false),
    );
  }

  @override
  Future<void> uploadIncidentPhoto({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    uploadedIncidentPhotos.add(storagePath);
  }

  @override
  Future<Map<String, dynamic>> upsertIncidentReportRow(
    Map<String, dynamic> payload,
  ) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    insertedReports.add(payload);
    return <String, dynamic>{
      'id': 'rep-${insertedReports.length}',
      ...payload,
      'created_at': '2026-06-10T10:00:00Z',
      'updated_at': '2026-06-10T10:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>?> fetchIncidentReportRowById(
    String reportId,
  ) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    for (final row in incidentReportFeedRows) {
      if (row['id'] == reportId) {
        return row;
      }
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>> updateIncidentReportRow({
    required String reportId,
    required Map<String, dynamic> updates,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastReportStatusUpdate = updates;
    return <String, dynamic>{
      'id': reportId,
      'site_id': 'site-1',
      'reporter_id': 'resident-1',
      'category': 'lampu_mati',
      'title': 'Lampu jalan mati',
      'description': 'Lampu pos 2 padam total.',
      'photo_path': 'site-1/incidents/resident-1/rep-1.jpg',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'status': updates['status'],
      'handled_by': updates['handled_by'],
      'resolution_note': updates['resolution_note'],
      'resolution_photo_path': updates['resolution_photo_path'],
      'resolved_at': updates['resolved_at'],
      'created_at': '2026-06-10T10:00:00Z',
      'updated_at': '2026-06-10T12:00:00Z',
    };
  }

  @override
  Future<String> createEvidenceSignedUrl({
    required String storagePath,
    required int expiresInSeconds,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    signedUrlRequests.add(
      (storagePath: storagePath, expiresInSeconds: expiresInSeconds),
    );
    return 'https://signed.example.test/$storagePath?exp=$expiresInSeconds';
  }

  @override
  Stream<List<Map<String, dynamic>>> watchEmptyHouseRows(String siteId) {
    return Stream<List<Map<String, dynamic>>>.value(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'watch-1',
        'site_id': siteId,
        'resident_id': 'resident-1',
        'house_label': 'Blok B-14',
        'latitude': -7.2575,
        'longitude': 112.7521,
        'start_date': '2026-06-12',
        'end_date': '2026-06-16',
        'emergency_contact': '08123456789',
        'notes': 'Lampu teras nyala otomatis',
        'status': 'active',
        'created_at': '2026-06-10T10:00:00Z',
      },
    ]);
  }

  @override
  Future<Map<String, dynamic>> insertEmptyHouseRow(
    Map<String, dynamic> payload,
  ) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    return <String, dynamic>{
      'id': 'watch-new',
      ...payload,
      'created_at': '2026-06-10T10:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>> updateEmptyHouseRow({
    required String watchId,
    required Map<String, dynamic> updates,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastEmptyHouseUpdate = updates;
    return <String, dynamic>{
      'id': watchId,
      'site_id': 'site-1',
      'resident_id': 'resident-1',
      'house_label': 'Blok B-14',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'start_date': '2026-06-12',
      'end_date': '2026-06-16',
      'emergency_contact': '08123456789',
      'notes': '',
      'status': updates['status'],
      'created_at': '2026-06-10T10:00:00Z',
    };
  }

  @override
  Future<Map<String, dynamic>> rpcReviewEmptyHouseWatch({
    required String watchId,
    required bool approve,
    required String note,
  }) async {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
    lastEmptyHouseReviewArgs = <String, dynamic>{
      'p_watch_id': watchId,
      'p_approve': approve,
      'p_note': note,
    };
    return <String, dynamic>{
      'id': watchId,
      'site_id': 'site-1',
      'resident_id': 'resident-1',
      'house_label': 'Blok B-14',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'start_date': '2026-06-12',
      'end_date': '2026-06-16',
      'emergency_contact': '08123456789',
      'notes': 'Mohon dicek malam hari',
      'status': approve ? 'active' : 'rejected',
      'approved_by': userId ?? 'admin-1',
      'approved_at': '2026-06-10T11:00:00Z',
      'review_note': note,
      'created_at': '2026-06-10T10:00:00Z',
    };
  }

  @override
  Stream<List<Map<String, dynamic>>> watchEmptyHouseCheckinRows(
    String watchId,
  ) {
    return Stream<List<Map<String, dynamic>>>.value(
      emptyHouseCheckinRows
          .where((row) => row['empty_house_watch_id'] == watchId)
          .toList(growable: false),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{'id': 'resident-1', 'full_name': 'Siti Aminah'},
      <String, dynamic>{'id': 'resident-2', 'full_name': 'Bapak Hendra'},
      <String, dynamic>{'id': 'officer-1', 'full_name': 'Pak Joko'},
      <String, dynamic>{'id': 'admin-1', 'full_name': 'Ketua RT'},
    ];
  }
}

void main() {
  group('SupabaseSosRepository', () {
    late _FakeSosRemoteDataSource remote;
    late DateTime now;
    late SupabaseSosRepository repo;

    setUp(() {
      remote = _FakeSosRemoteDataSource();
      now = DateTime.utc(2026, 6, 10, 20, 0, 0);
      repo = SupabaseSosRepository.withDataSource(
        remoteDataSource: remote,
        photoReader: (_) async => Uint8List.fromList([1, 2, 3]),
        clock: () => now,
      );
    });

    test('triggers SOS, dispatches FCM alert, enforces 30s debounce, and survives transient FCM errors', () async {
      final first = await repo.triggerSos(
        siteId: 'site-1',
        category: SosCategory.kebakaran,
        latitude: -7.2575,
        longitude: 112.7521,
        addressNote: 'Blok C-02',
      );
      expect(first.status, SosStatus.open);
      expect(remote.dispatchedSosIds, ['sos-1']);

      // Re-triggering within 30 seconds throws ConflictFailure.
      now = now.add(const Duration(seconds: 15));
      await expectLater(
        repo.triggerSos(
          siteId: 'site-1',
          latitude: -7.2575,
          longitude: 112.7521,
        ),
        throwsA(
          isA<ConflictFailure>().having(
            (f) => f.code,
            'code',
            'SOS_COOLDOWN_ACTIVE',
          ),
        ),
      );

      // After 30 seconds, even if Edge Function throws transiently, DB SOS creation still succeeds.
      now = now.add(const Duration(seconds: 20));
      remote.failEdgeDispatch = true;
      final second = await repo.triggerSos(
        siteId: 'site-1',
        latitude: -7.2575,
        longitude: 112.7521,
      );
      expect(second.id, 'sos-1');
    });

    test('handles acknowledge, on-scene, resolve with photo, cancelFalseAlarm, and device tokens', () async {
      remote.userId = 'officer-1';
      final acked = await repo.acknowledgeSos('sos-1');
      expect(acked.status, SosStatus.acknowledged);

      final onScene = await repo.markOnScene('sos-1');
      expect(onScene.status, SosStatus.onScene);

      await expectLater(
        repo.resolveSos(sosId: 'sos-1', resolutionNote: 'ok'),
        throwsA(isA<ValidationFailure>()),
      );

      final resolved = await repo.resolveSos(
        sosId: 'sos-1',
        resolutionNote: 'Situasi terkendali, warga aman.',
        localPhotoPath: '/local/resolved.jpg',
      );
      expect(resolved.status, SosStatus.resolved);
      expect(
        remote.uploadedResolutionPaths,
        ['site-1/sos/officer-1/resolved_sos-1.jpg'],
      );

      final resolvedWithBytes = await repo.resolveSos(
        sosId: 'sos-2',
        resolutionNote: 'Api berhasil dipadamkan.',
        resolutionPhotoBytes: Uint8List.fromList([9, 8, 7]),
      );
      expect(
        resolvedWithBytes.resolutionPhotoPath,
        'site-1/sos/officer-1/resolved_sos-2.jpg',
      );
      expect(
        remote.uploadedResolutionPaths.last,
        'site-1/sos/officer-1/resolved_sos-2.jpg',
      );

      final signedUrl = await repo.createEvidenceSignedUrl(
        'site-1/sos/officer-1/resolved_sos-1.jpg',
        expiresInSeconds: 1800,
      );
      expect(
        signedUrl,
        'https://signed.example.test/site-1/sos/officer-1/resolved_sos-1.jpg?exp=1800',
      );
      await expectLater(
        repo.createEvidenceSignedUrl('   '),
        throwsA(isA<ValidationFailure>()),
      );

      remote.userId = 'resident-1';
      final cancelled = await repo.cancelFalseAlarm(
        sosId: 'sos-1',
        cancelReason: 'Tidak sengaja tertekan anak',
      );
      expect(cancelled.status, SosStatus.cancelledFalseAlarm);

      await repo.registerDeviceFcmToken(
        fcmToken: 'fcm-token-123',
        platform: DevicePlatform.android,
      );
      expect(remote.lastDeviceTokenPayload?['p_fcm_token'], 'fcm-token-123');
      expect(remote.lastDeviceTokenPayload?['p_platform'], 'android');

      await repo.removeDeviceFcmToken('fcm-token-123');
      expect(remote.lastDeletedToken, 'fcm-token-123');

      final active = await repo.watchActiveSos('site-1').first;
      expect(active.single.reporterName, 'Siti Aminah');
      expect(active.single.responderName, 'Pak Joko');
    });

    test(
      'registerDeviceFcmToken and removeDeviceFcmToken call 0010 claim/unregister RPCs and support multi-account handoff',
      () async {
        remote.userId = null;
        await expectLater(
          repo.registerDeviceFcmToken(
            fcmToken: 'tok-unauth',
            platform: DevicePlatform.android,
          ),
          throwsA(
            isA<AuthFailure>().having((f) => f.code, 'code', 'AUTH_REQUIRED'),
          ),
        );
        // Unauthenticated remove is a safe no-op.
        await repo.removeDeviceFcmToken('tok-unauth');
        expect(remote.unregisterDeviceTokenCalls, isEmpty);

        remote.userId = 'resident-1';
        await expectLater(
          repo.registerDeviceFcmToken(
            fcmToken: '   ',
            platform: DevicePlatform.android,
          ),
          throwsA(
            isA<ValidationFailure>().having(
              (f) => f.code,
              'code',
              'FCM_TOKEN_EMPTY',
            ),
          ),
        );

        await repo.removeDeviceFcmToken('   ');
        expect(remote.unregisterDeviceTokenCalls, isEmpty);

        // Account A claims the shared physical phone token.
        await repo.registerDeviceFcmToken(
          fcmToken: '  fcm-shared-phone-token  ',
          platform: DevicePlatform.android,
        );
        expect(
          remote.deviceTokenOwners['fcm-shared-phone-token'],
          (userId: 'resident-1', platform: 'android'),
        );

        // Account B signs in on the same phone and reclaims ownership without RLS conflict.
        remote.userId = 'officer-1';
        await repo.registerDeviceFcmToken(
          fcmToken: 'fcm-shared-phone-token',
          platform: DevicePlatform.ios,
        );
        expect(
          remote.deviceTokenOwners['fcm-shared-phone-token'],
          (userId: 'officer-1', platform: 'ios'),
        );

        // A stale unregister by Account A does not remove Account B's claimed token.
        remote.userId = 'resident-1';
        await repo.removeDeviceFcmToken('fcm-shared-phone-token');
        expect(
          remote.deviceTokenOwners['fcm-shared-phone-token'],
          (userId: 'officer-1', platform: 'ios'),
        );

        // Unregister by current owner Account B removes the token cleanly.
        remote.userId = 'officer-1';
        await repo.removeDeviceFcmToken('  fcm-shared-phone-token  ');
        expect(remote.deviceTokenOwners, isEmpty);

        // Verify _SupabaseSosRemoteDataSource invokes exact 0010 RPC names and params.
        final invokedRpcs = <({String fn, Map<String, dynamic>? params})>[];
        final dataSource = SupabaseSosRepository.createRemoteDataSourceForTest(
          client: _RecordingSupabaseClient(),
          rpcInvoker: (fn, {params}) async {
            invokedRpcs.add((fn: fn, params: params));
            return null;
          },
        );
        await dataSource.rpcRegisterMyDeviceToken(
          fcmToken: 'tok-live-1',
          platform: 'android',
        );
        await dataSource.rpcUnregisterMyDeviceToken(fcmToken: 'tok-live-1');

        expect(invokedRpcs, hasLength(2));
        expect(invokedRpcs[0].fn, 'register_my_device_token');
        expect(invokedRpcs[0].params, <String, dynamic>{
          'p_fcm_token': 'tok-live-1',
          'p_platform': 'android',
        });
        expect(invokedRpcs[1].fn, 'unregister_my_device_token');
        expect(invokedRpcs[1].params, <String, dynamic>{
          'p_fcm_token': 'tok-live-1',
        });
      },
    );

    test(
      'acknowledgeSos, markOnScene, resolveSos, and cancelFalseAlarm trigger best-effort dispatch-sos-alert and survive Edge Function errors',
      () async {
        remote.userId = 'officer-1';
        await repo.acknowledgeSos('sos-ack');
        await repo.markOnScene('sos-scene');
        await repo.resolveSos(
          sosId: 'sos-res',
          resolutionNote: 'Situasi sudah aman.',
        );
        remote.userId = 'resident-1';
        await repo.cancelFalseAlarm(
          sosId: 'sos-cancel',
          cancelReason: 'Salah tekan tombol.',
        );

        expect(remote.dispatchCalls, <({String sosId, bool isEscalation})>[
          (sosId: 'sos-ack', isEscalation: false),
          (sosId: 'sos-scene', isEscalation: false),
          (sosId: 'sos-res', isEscalation: false),
          (sosId: 'sos-cancel', isEscalation: false),
        ]);

        // Even when dispatch-sos-alert throws transiently, all four mutations succeed.
        remote.failEdgeDispatch = true;
        remote.userId = 'officer-1';
        final ack = await repo.acknowledgeSos('sos-err-1');
        final onScene = await repo.markOnScene('sos-err-2');
        final resolved = await repo.resolveSos(
          sosId: 'sos-err-3',
          resolutionNote: 'Terkendali meski FCM gagal.',
        );

        remote.userId = 'resident-1';
        await repo.triggerSos(
          siteId: 'site-1',
          latitude: -7.2575,
          longitude: 112.7521,
        );
        final cancelled = await repo.cancelFalseAlarm(
          sosId: 'sos-err-4',
          cancelReason: 'Alarm palsu uji coba.',
        );

        expect(ack.status, SosStatus.acknowledged);
        expect(onScene.status, SosStatus.onScene);
        expect(resolved.status, SosStatus.resolved);
        expect(cancelled.status, SosStatus.cancelledFalseAlarm);

        // Cooldown was still cleared by cancelFalseAlarm even though Edge Function threw.
        final retriggered = await repo.triggerSos(
          siteId: 'site-1',
          latitude: -7.2575,
          longitude: 112.7521,
        );
        expect(retriggered.status, SosStatus.open);
      },
    );

    test('supports 2-tier Option C triggerSos, triggerNearbySos with 110/112 mapping, and broadcastSosToResidents', () async {
      await expectLater(
        repo.triggerSos(
          siteId: 'site-1',
          tier: SosTier.massal,
          broadcastRadiusMeters: 25,
          latitude: -7.2575,
          longitude: 112.7521,
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.code,
            'code',
            'SOS_INVALID_RADIUS',
          ),
        ),
      );

      final massal = await repo.triggerSos(
        siteId: 'site-1',
        category: SosCategory.kebakaran,
        tier: SosTier.massal,
        broadcastRadiusMeters: 250,
        latitude: -7.2575,
        longitude: 112.7521,
        addressNote: 'Blok D-03',
      );
      expect(massal.tier, SosTier.massal);
      expect(massal.broadcastRadiusMeters, 250);
      expect(massal.isBroadcastToResidents, isTrue);
      expect(remote.lastInsertedSosPayload?['tier'], 'massal');
      expect(remote.lastInsertedSosPayload?['broadcast_radius_m'], 250);
      expect(
        remote.lastInsertedSosPayload?['broadcast_to_residents_at'],
        isNotNull,
      );

      // Nearby SOS routes to nearest active site and invokes FCM dispatch.
      remote.userId = 'resident-unregistered';
      final nearby = await repo.triggerNearbySos(
        latitude: -7.2580,
        longitude: 112.7525,
        category: SosCategory.medis,
        tier: SosTier.regu,
        addressNote: 'Depan Minimarket',
      );
      expect(nearby.siteId, 'site-nearest');
      expect(nearby.tier, SosTier.regu);
      expect(remote.lastNearbySosArgs?['p_tier'], 'regu');
      expect(remote.dispatchedSosIds, contains('sos-nearby-1'));

      // NO_NEARBY_SITE_110_112 maps cleanly to ValidationFailure.
      now = now.add(const Duration(seconds: 40));
      remote.nextError = const PostgrestException(
        message:
            'NO_NEARBY_SITE_110_112: Tidak ditemukan wilayah ronda aktif dalam radius 1 km.',
        code: 'P0002',
      );
      await expectLater(
        repo.triggerNearbySos(
          latitude: -7.9000,
          longitude: 113.0000,
        ),
        throwsA(
          isA<ValidationFailure>()
              .having((f) => f.code, 'code', 'NO_NEARBY_SITE_110_112')
              .having((f) => f.message, 'message', contains('110')),
        ),
      );

      // Staff manual broadcast escalates to residents and invokes dispatch-sos-alert with isEscalation=true.
      remote.userId = 'officer-1';
      final broadcasted = await repo.broadcastSosToResidents(
        sosId: 'sos-1',
        radiusMeters: 200,
      );
      expect(broadcasted.tier, SosTier.massal);
      expect(broadcasted.isBroadcastToResidents, isTrue);
      expect(remote.lastBroadcastArgs?['p_sos_id'], 'sos-1');
      expect(remote.lastBroadcastArgs?['p_radius_m'], 200);
      expect(
        remote.dispatchCalls.last,
        (sosId: 'sos-1', isEscalation: true),
      );
    });

    testWidgets(
      'watchSosRows uses unique Realtime channels, dual-cadence 4s/10s polling for activeOnly, and stops when history is idle',
      (tester) async {
        final client = _RecordingSupabaseClient();
        var activeFetchCount = 0;
        var historyFetchCount = 0;
        var activeRows = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-live-1',
            'site_id': 'site-1',
            'status': 'open',
          },
        ];
        var historyRows = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-hist-1',
            'site_id': 'site-1',
            'status': 'resolved',
          },
        ];

        final dataSource = SupabaseSosRepository.createRemoteDataSourceForTest(
          client: client,
          sosRowsFetcher: ({
            required String siteId,
            required bool activeOnly,
            required int limit,
          }) async {
            if (activeOnly) {
              activeFetchCount++;
              return activeRows;
            }
            historyFetchCount++;
            return historyRows;
          },
        );

        final firstEvents = <List<Map<String, dynamic>>>[];
        final secondEvents = <List<Map<String, dynamic>>>[];
        final historyEvents = <List<Map<String, dynamic>>>[];

        final sub1 = dataSource
            .watchSosRows(siteId: 'site-1', activeOnly: true)
            .listen(firstEvents.add);
        final sub2 = dataSource
            .watchSosRows(siteId: 'site-1', activeOnly: true)
            .listen(secondEvents.add);
        final historySub = dataSource
            .watchSosRows(siteId: 'site-1', activeOnly: false)
            .listen(historyEvents.add);

        await tester.pump();

        expect(client.createdChannels, hasLength(3));
        final firstChannel = client.createdChannels[0];
        final secondChannel = client.createdChannels[1];
        final historyChannel = client.createdChannels[2];
        expect(firstChannel.name, startsWith('sos_events:site-1:active:'));
        expect(secondChannel.name, startsWith('sos_events:site-1:active:'));
        expect(historyChannel.name, startsWith('sos_events:site-1:history:'));
        expect(firstChannel.name, isNot(secondChannel.name));
        expect(firstChannel.subscribed, isTrue);
        expect(secondChannel.subscribed, isTrue);
        expect(historyChannel.subscribed, isTrue);
        expect(activeFetchCount, 2);
        expect(historyFetchCount, 1);

        // Cancelling sub1 removes only its own channel and keeps sub2 subscribed.
        await sub1.cancel();
        await tester.pump();
        expect(client.removedChannelNames, [firstChannel.name]);
        expect(secondChannel.removed, isFalse);

        // While an active row exists, sub2 polls every 4 seconds (not at 3s).
        final countBeforeActivePoll = activeFetchCount;
        await tester.pump(const Duration(seconds: 3));
        expect(activeFetchCount, countBeforeActivePoll);
        await tester.pump(const Duration(seconds: 1));
        expect(activeFetchCount, countBeforeActivePoll + 1);

        // Transition to idle (no active rows) switches activeOnly stream to 10s watchdog polling.
        activeRows = const <Map<String, dynamic>>[];
        await tester.pump(const Duration(seconds: 4));
        final countAfterIdle = activeFetchCount;
        expect(secondEvents.last, isEmpty);

        // No poll at 4s or 9s while idle; watchdog fires at 10s.
        await tester.pump(const Duration(seconds: 9));
        expect(activeFetchCount, countAfterIdle);

        // New active SOS appears while WebSocket is silent; 10s watchdog detects it and returns to 4s cadence.
        activeRows = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-live-2',
            'site_id': 'site-1',
            'status': 'open',
          },
        ];
        await tester.pump(const Duration(seconds: 1));
        final countAfterWatchdog = activeFetchCount;
        expect(countAfterWatchdog, countAfterIdle + 1);
        expect(secondEvents.last.single['id'], 'sos-live-2');

        await tester.pump(const Duration(seconds: 4));
        expect(activeFetchCount, countAfterWatchdog + 1);

        // History stream with no active rows never polled during all elapsed time.
        expect(historyFetchCount, 1);

        // Realtime change on history stream with an active row starts 4s polling, then stops once resolved.
        historyRows = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-hist-active',
            'site_id': 'site-1',
            'status': 'on_scene',
          },
        ];
        historyChannel.emitChange();
        await tester.pump();
        expect(historyFetchCount, 2);

        historyRows = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-hist-active',
            'site_id': 'site-1',
            'status': 'resolved',
          },
        ];
        await tester.pump(const Duration(seconds: 4));
        expect(historyFetchCount, 3);

        await tester.pump(const Duration(seconds: 20));
        expect(historyFetchCount, 3);

        // Cancelling remaining subscriptions tears down timers and channels with zero leaks.
        final countBeforeCancel = activeFetchCount;
        await sub2.cancel();
        await historySub.cancel();
        await tester.pump(const Duration(seconds: 15));
        expect(activeFetchCount, countBeforeCancel);
        expect(client.removedChannelNames, [
          firstChannel.name,
          secondChannel.name,
          historyChannel.name,
        ]);
      },
    );

    testWidgets(
      'watchSosRows prevents overlapping fetches while in flight and cancels cleanly mid-fetch',
      (tester) async {
        final client = _RecordingSupabaseClient();
        var fetchCalls = 0;
        var inFlight = 0;
        var maxConcurrent = 0;
        Completer<List<Map<String, dynamic>>>? slowFetch;

        final dataSource = SupabaseSosRepository.createRemoteDataSourceForTest(
          client: client,
          sosRowsFetcher: ({
            required String siteId,
            required bool activeOnly,
            required int limit,
          }) async {
            fetchCalls++;
            inFlight++;
            if (inFlight > maxConcurrent) {
              maxConcurrent = inFlight;
            }
            try {
              if (slowFetch != null) {
                final pending = slowFetch!;
                slowFetch = null;
                return await pending.future;
              }
              return const <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'sos-slow-1',
                  'site_id': 'site-1',
                  'status': 'open',
                },
              ];
            } finally {
              inFlight--;
            }
          },
        );

        final sub = dataSource
            .watchSosRows(siteId: 'site-1', activeOnly: true)
            .listen((_) {});
        await tester.pump();
        expect(fetchCalls, 1);

        // Next 4s tick starts a slow fetch; a second tick at 8s must not stack concurrently.
        final pendingFetch = Completer<List<Map<String, dynamic>>>();
        slowFetch = pendingFetch;
        await tester.pump(const Duration(seconds: 4));
        expect(fetchCalls, 2);
        expect(inFlight, 1);

        await tester.pump(const Duration(seconds: 4));
        expect(fetchCalls, 2);
        expect(maxConcurrent, 1);

        // Complete slow fetch and verify next 4s tick runs normally.
        pendingFetch.complete(const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-slow-1',
            'site_id': 'site-1',
            'status': 'open',
          },
        ]);
        await tester.pump();
        expect(inFlight, 0);

        await tester.pump(const Duration(seconds: 4));
        expect(fetchCalls, 3);

        // Cancelling mid-fetch leaves zero timers running after completion.
        final midCancelFetch = Completer<List<Map<String, dynamic>>>();
        slowFetch = midCancelFetch;
        await tester.pump(const Duration(seconds: 4));
        expect(fetchCalls, 4);
        await sub.cancel();
        midCancelFetch.complete(const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-slow-1',
            'site_id': 'site-1',
            'status': 'open',
          },
        ]);
        await tester.pump(const Duration(seconds: 10));
        expect(fetchCalls, 4);
      },
    );
  });

  group('SupabaseReportRepository', () {
    late _FakeReportRemoteDataSource remote;
    late _InMemoryReportQueue queueStore;
    late _FakeConnectivity connectivity;
    late List<String> deletedPhotos;
    late DateTime reportNow;
    late SupabaseReportRepository repo;

    setUp(() {
      remote = _FakeReportRemoteDataSource();
      queueStore = _InMemoryReportQueue();
      connectivity = _FakeConnectivity();
      deletedPhotos = <String>[];
      reportNow = DateTime.utc(2026, 6, 10, 12, 0, 0);
      repo = SupabaseReportRepository.withDataSource(
        remoteDataSource: remote,
        queueStore: queueStore,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([4, 5, 6]),
        photoDeleter: (path) async => deletedPhotos.add(path),
        clock: () => reportNow,
      );
    });

    test('supports offline incident report queueing, flush, and status triage updates', () async {
      connectivity.online = false;
      final queued = await repo.submitIncidentReport(
        siteId: 'site-1',
        category: IncidentCategory.lampuMati,
        title: 'Lampu taman padam',
        description: 'Lampu dekat taman bermain padam sejak malam.',
        localPhotoPath: '/local/lampu.jpg',
        latitude: -7.2575,
        longitude: 112.7521,
        clientEventId: 'rep-evt-1',
      );
      expect(queued.clientEventId, 'rep-evt-1');
      expect(queueStore.reports.containsKey('rep-evt-1'), isTrue);
      expect(deletedPhotos, isEmpty);

      connectivity.online = true;
      final synced = await repo.flushOfflineReports(siteId: 'site-1');
      expect(synced, 1);
      expect(queueStore.reports, isEmpty);
      expect(
        remote.uploadedIncidentPhotos,
        ['site-1/incidents/resident-1/rep-evt-1.jpg'],
      );
      expect(deletedPhotos, ['/local/lampu.jpg']);

      // Online SocketException falls back to queue cleanly.
      remote.nextError = const SocketException('No internet');
      await repo.submitIncidentReport(
        siteId: 'site-1',
        category: IncidentCategory.kerusakanFasilitas,
        title: 'Portal patah',
        description: 'Portal timur rusak terkena truk.',
        localPhotoPath: '/local/portal.jpg',
        latitude: -7.2575,
        longitude: 112.7521,
        clientEventId: 'rep-evt-2',
      );
      expect(queueStore.reports.containsKey('rep-evt-2'), isTrue);

      final updated = await repo.updateReportStatus(
        reportId: 'rep-1',
        status: IncidentStatus.resolved,
        resolutionNote: 'Bohlam sudah diganti.',
      );
      expect(updated.status, IncidentStatus.resolved);
      expect(remote.lastReportStatusUpdate?['resolution_note'], 'Bohlam sudah diganti.');
    });

    test('validates empty house watch dates/contact and handles return/cancel + RLS errors', () async {
      await expectLater(
        repo.createEmptyHouseWatch(
          siteId: 'site-1',
          houseLabel: 'Blok B-14',
          latitude: -7.2575,
          longitude: 112.7521,
          startDate: DateTime.utc(2026, 6, 20),
          endDate: DateTime.utc(2026, 6, 15),
          emergencyContact: '08123456789',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      final watch = await repo.createEmptyHouseWatch(
        siteId: 'site-1',
        houseLabel: 'Blok B-14',
        latitude: -7.2575,
        longitude: 112.7521,
        startDate: DateTime.utc(2026, 6, 12),
        endDate: DateTime.utc(2026, 6, 16),
        emergencyContact: '08123456789',
        notes: 'Mohon dicek malam hari',
      );
      expect(watch.status, EmptyHouseStatus.pendingApproval);

      // Admin approves and rejects empty house watches via review_empty_house_watch RPC.
      remote.userId = 'admin-1';
      final approved = await repo.approveEmptyHouseWatch(
        watchId: watch.id,
        approve: true,
        note: 'Terverifikasi oleh Ketua RT',
      );
      expect(approved.status, EmptyHouseStatus.active);
      expect(approved.approvedBy, 'admin-1');
      expect(approved.reviewNote, 'Terverifikasi oleh Ketua RT');
      expect(remote.lastEmptyHouseReviewArgs?['p_approve'], isTrue);

      final rejected = await repo.reviewEmptyHouseWatch(
        watchId: watch.id,
        approve: false,
        note: 'Alamat rumah belum sesuai',
      );
      expect(rejected.status, EmptyHouseStatus.rejected);
      expect(remote.lastEmptyHouseReviewArgs?['p_approve'], isFalse);

      remote.userId = 'resident-1';
      final returned = await repo.markResidentReturned(watch.id);
      expect(returned.status, EmptyHouseStatus.returned);

      final cancelled = await repo.cancelEmptyHouseWatch(watch.id);
      expect(cancelled.status, EmptyHouseStatus.cancelled);

      final watches = await repo.watchEmptyHouseWatches('site-1').first;
      expect(watches.single.residentName, 'Siti Aminah');

      remote.nextError = const PostgrestException(
        message: 'RLS denied',
        code: '42501',
      );
      await expectLater(
        repo.markResidentReturned('other-resident-watch'),
        throwsA(isA<PermissionFailure>()),
      );
    });

    test('passes isAnonymous, masks anonymous reporters for residents only, and streams empty-house check-ins', () async {
      final submitted = await repo.submitIncidentReport(
        siteId: 'site-1',
        category: IncidentCategory.gangguanKetertiban,
        title: 'Suara bising tengah malam',
        description: 'Kerumunan depan taman bermain pukul 01:00.',
        localPhotoPath: '/local/bising.jpg',
        latitude: -7.2575,
        longitude: 112.7521,
        isAnonymous: true,
        clientEventId: 'rep-anon-1',
      );
      expect(submitted.isAnonymous, isTrue);
      expect(remote.insertedReports.last['is_anonymous'], isTrue);

      remote.incidentReportFeedRows = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'rep-anon',
          'site_id': 'site-1',
          'reporter_id': 'resident-2',
          'category': 'gangguan_ketertiban',
          'title': 'Suara bising tengah malam',
          'description': 'Kerumunan depan taman bermain.',
          'photo_path': 'site-1/incidents/resident-2/rep-anon.jpg',
          'latitude': -7.2575,
          'longitude': 112.7521,
          'status': 'open',
          'is_anonymous': true,
          'created_at': '2026-06-10T18:00:00Z',
          'updated_at': '2026-06-10T18:00:00Z',
        },
      ];

      // Resident caller sees Warga (Anonim) and masked reporterId.
      remote.userId = 'resident-1';
      remote.callerSiteRole = SiteRole.resident;
      final residentView = await repo.watchIncidentReports(siteId: 'site-1').first;
      expect(residentView.single.isAnonymous, isTrue);
      expect(residentView.single.reporterName, 'Warga (Anonim)');
      expect(
        residentView.single.reporterId,
        '00000000-0000-0000-0000-000000000000',
      );

      // Officer/Admin caller sees the true reporter name while isAnonymous stays true.
      remote.userId = 'officer-1';
      remote.callerSiteRole = SiteRole.officer;
      final staffView = await repo.watchIncidentReports(siteId: 'site-1').first;
      expect(staffView.single.isAnonymous, isTrue);
      expect(staffView.single.reporterName, 'Bapak Hendra');
      expect(staffView.single.reporterId, 'resident-2');

      // Empty house check-in stream maps no-QR check-ins with hydrated officer names.
      remote.emptyHouseCheckinRows = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'chk-ehw-1',
          'client_event_id': 'evt-ehw-1',
          'site_id': 'site-1',
          'checkpoint_id': null,
          'empty_house_watch_id': 'watch-1',
          'empty_house_watches': <String, dynamic>{'house_label': 'Blok B-14'},
          'officer_id': 'officer-1',
          'qr_token_version_scanned': 0,
          'photo_path': 'site-1/checkins/officer-1/evt-ehw-1.jpg',
          'photo_sha256': 'a' * 64,
          'captured_at_client': '2026-06-13T18:10:00Z',
          'synced_at_server': '2026-06-13T18:10:05Z',
          'latitude': -7.2575,
          'longitude': 112.7521,
          'accuracy_m': 8.5,
          'distance_m': 6.0,
          'is_mocked': false,
          'is_offline_submission': false,
          'officer_note': 'Pagar terkunci, lampu teras menyala',
          'auto_status': 'auto_verified',
          'flag_reasons': <String>[],
          'effective_status': 'auto_verified',
          'created_at': '2026-06-13T18:10:05Z',
        },
      ];

      final logs = await repo.watchEmptyHouseCheckins('watch-1').first;
      expect(logs, hasLength(1));
      expect(logs.single.isEmptyHouseCheckin, isTrue);
      expect(logs.single.emptyHouseLabel, 'Blok B-14');
      expect(logs.single.officerName, 'Pak Joko');
    });

    test('uploads incident resolution photos (bytes and local path), sets/clears resolvedAt, and creates signed URLs', () async {
      remote.userId = 'officer-1';
      final expectedMs = reportNow.millisecondsSinceEpoch;

      // Upload from raw bytes with explicit siteId.
      final resolvedWithBytes = await repo.updateReportStatus(
        reportId: 'rep-1',
        siteId: 'site-1',
        status: IncidentStatus.resolved,
        resolutionNote: 'Lampu jalan sudah diganti.',
        resolutionPhotoBytes: Uint8List.fromList([1, 2, 3, 4]),
      );
      final expectedPath =
          'site-1/incidents/officer-1/resolution_rep-1_$expectedMs.jpg';
      expect(remote.uploadedIncidentPhotos.last, expectedPath);
      expect(resolvedWithBytes.resolutionPhotoPath, expectedPath);
      expect(resolvedWithBytes.resolvedAt, reportNow);
      expect(remote.lastReportStatusUpdate?['resolution_photo_path'], expectedPath);
      expect(
        remote.lastReportStatusUpdate?['resolved_at'],
        reportNow.toIso8601String(),
      );

      // Upload from localResolutionPhotoPath resolving siteId from fetched report row.
      reportNow = reportNow.add(const Duration(minutes: 5));
      final secondMs = reportNow.millisecondsSinceEpoch;
      final resolvedWithPath = await repo.updateReportStatus(
        reportId: 'rep-1',
        status: IncidentStatus.resolved,
        resolutionNote: 'Foto perbaikan terbaru.',
        localResolutionPhotoPath: '/local/fix.jpg',
      );
      final expectedSecondPath =
          'site-1/incidents/officer-1/resolution_rep-1_$secondMs.jpg';
      expect(remote.uploadedIncidentPhotos.last, expectedSecondPath);
      expect(resolvedWithPath.resolutionPhotoPath, expectedSecondPath);
      expect(resolvedWithPath.resolvedAt, reportNow);

      // Reopening clears resolved_at.
      final reopened = await repo.updateReportStatus(
        reportId: 'rep-1',
        status: IncidentStatus.inProgress,
        resolutionNote: 'Perlu pengecekan ulang.',
      );
      expect(reopened.resolvedAt, isNull);
      expect(remote.lastReportStatusUpdate?['resolved_at'], isNull);

      // Signed URL creation validates non-empty path and clamps expiry.
      final signed = await repo.createEvidenceSignedUrl(
        expectedPath,
        expiresInSeconds: 3600,
      );
      expect(signed, 'https://signed.example.test/$expectedPath?exp=3600');
      await expectLater(
        repo.createEvidenceSignedUrl(''),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
