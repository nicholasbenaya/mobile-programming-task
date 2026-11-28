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

class _FakeSosRemoteDataSource implements SosRemoteDataSource {
  String? userId = 'resident-1';
  Object? nextError;
  bool failEdgeDispatch = false;

  final List<String> dispatchedSosIds = <String>[];
  final List<String> uploadedResolutionPaths = <String>[];
  Map<String, dynamic>? lastDeviceTokenPayload;
  String? lastDeletedToken;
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
    return <String, dynamic>{
      'id': 'sos-1',
      ...payload,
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
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{'id': 'resident-1', 'full_name': 'Siti Aminah'},
      <String, dynamic>{'id': 'officer-1', 'full_name': 'Pak Joko'},
    ];
  }

  @override
  Future<void> upsertDeviceTokenRow(Map<String, dynamic> payload) async {
    lastDeviceTokenPayload = payload;
  }

  @override
  Future<void> deleteDeviceTokenRow({
    required String userId,
    required String fcmToken,
  }) async {
    lastDeletedToken = fcmToken;
  }
}

class _FakeReportRemoteDataSource implements ReportRemoteDataSource {
  String? userId = 'resident-1';
  Object? nextError;

  final List<String> uploadedIncidentPhotos = <String>[];
  final List<Map<String, dynamic>> insertedReports = <Map<String, dynamic>>[];
  Map<String, dynamic>? lastReportStatusUpdate;
  Map<String, dynamic>? lastEmptyHouseUpdate;

  @override
  String? get currentUserId => userId;

  @override
  Stream<List<Map<String, dynamic>>> watchIncidentReportRows({
    required String siteId,
    required IncidentReportFilter filter,
  }) {
    return Stream<List<Map<String, dynamic>>>.value(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'rep-1',
        'site_id': siteId,
        'reporter_id': 'resident-1',
        'category': 'lampu_mati',
        'title': 'Lampu jalan mati',
        'description': 'Lampu pos 2 padam total.',
        'photo_path': '$siteId/incidents/resident-1/rep-1.jpg',
        'latitude': -7.2575,
        'longitude': 112.7521,
        'status': 'open',
        'created_at': '2026-06-10T10:00:00Z',
        'updated_at': '2026-06-10T10:00:00Z',
      },
    ]);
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
      'created_at': '2026-06-10T10:00:00Z',
      'updated_at': '2026-06-10T12:00:00Z',
    };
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
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{'id': 'resident-1', 'full_name': 'Siti Aminah'},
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
        ['site-1/sos/officer-1/sos-1_resolved.jpg'],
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
      expect(remote.lastDeviceTokenPayload?['fcm_token'], 'fcm-token-123');

      await repo.removeDeviceFcmToken('fcm-token-123');
      expect(remote.lastDeletedToken, 'fcm-token-123');

      final active = await repo.watchActiveSos('site-1').first;
      expect(active.single.reporterName, 'Siti Aminah');
      expect(active.single.responderName, 'Pak Joko');
    });
  });

  group('SupabaseReportRepository', () {
    late _FakeReportRemoteDataSource remote;
    late _InMemoryReportQueue queueStore;
    late _FakeConnectivity connectivity;
    late List<String> deletedPhotos;
    late SupabaseReportRepository repo;

    setUp(() {
      remote = _FakeReportRemoteDataSource();
      queueStore = _InMemoryReportQueue();
      connectivity = _FakeConnectivity();
      deletedPhotos = <String>[];
      repo = SupabaseReportRepository.withDataSource(
        remoteDataSource: remote,
        queueStore: queueStore,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([4, 5, 6]),
        photoDeleter: (path) async => deletedPhotos.add(path),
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
      expect(watch.status, EmptyHouseStatus.active);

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
  });
}
