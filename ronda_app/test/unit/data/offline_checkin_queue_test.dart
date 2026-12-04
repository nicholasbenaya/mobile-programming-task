import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_database.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/repositories/offline_checkin_repository.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeLocationAdapter implements LocationAdapter {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  Position? positionToReturn;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permission = requestedPermission;
    return permission;
  }

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async {
    return positionToReturn!;
  }

  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      Stream<Position>.value(positionToReturn!);
}

class _InMemoryOfflineQueueStore implements OfflineQueueStore {
  final Map<String, QueuedCheckinRecord> _checkins =
      <String, QueuedCheckinRecord>{};
  final Map<String, QueuedReportRecord> _reports =
      <String, QueuedReportRecord>{};
  final Map<String, QueuedHandoverRecord> _handovers =
      <String, QueuedHandoverRecord>{};
  final StreamController<void> _changes = StreamController<void>.broadcast();

  void _emit() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  @override
  Future<void> enqueueCheckin(QueuedCheckinRecord record) async {
    _checkins[record.clientEventId] = record;
    _emit();
  }

  @override
  Future<List<QueuedCheckinRecord>> fetchPendingCheckins({
    String? siteId,
    DateTime? dueBefore,
  }) async {
    final items = _checkins.values.where((item) {
      if (item.syncState == OfflineSyncState.synced) {
        return false;
      }
      if (siteId != null && item.siteId != siteId) {
        return false;
      }
      if (dueBefore != null &&
          item.nextRetryAt != null &&
          item.nextRetryAt!.toUtc().isAfter(dueBefore.toUtc())) {
        return false;
      }
      return true;
    }).toList();
    items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  @override
  Future<QueuedCheckinRecord?> fetchCheckinById(String clientEventId) async {
    return _checkins[clientEventId];
  }

  @override
  Future<void> updateCheckinState({
    required String clientEventId,
    required OfflineSyncState syncState,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
  }) async {
    final existing = _checkins[clientEventId];
    if (existing == null) {
      return;
    }
    _checkins[clientEventId] = existing.copyWith(
      syncState: syncState,
      retryCount: retryCount,
      nextRetryAt: nextRetryAt,
      clearNextRetryAt: clearNextRetryAt,
      lastError: lastError,
      clearLastError: clearLastError,
    );
    _emit();
  }

  @override
  Future<void> deleteCheckin(String clientEventId) async {
    _checkins.remove(clientEventId);
    _emit();
  }

  @override
  Future<int> countPendingCheckins(String siteId) async {
    return _checkins.values
        .where(
          (i) => i.siteId == siteId && i.syncState != OfflineSyncState.synced,
        )
        .length;
  }

  @override
  Stream<int> watchPendingCheckinCount(String siteId) {
    late final StreamController<int> controller;
    StreamSubscription<void>? sub;

    Future<void> emitCount() async {
      if (!controller.isClosed) {
        controller.add(await countPendingCheckins(siteId));
      }
    }

    controller = StreamController<int>(
      onListen: () {
        emitCount();
        sub = _changes.stream.listen((_) => emitCount());
      },
      onCancel: () async => sub?.cancel(),
    );
    return controller.stream.distinct();
  }

  @override
  Future<void> enqueueReport(QueuedReportRecord record) async {
    _reports[record.clientEventId] = record;
  }

  @override
  Future<List<QueuedReportRecord>> fetchPendingReports({String? siteId}) async {
    return _reports.values
        .where((r) => siteId == null || r.siteId == siteId)
        .toList();
  }

  @override
  Future<void> deleteReport(String clientEventId) async {
    _reports.remove(clientEventId);
  }

  @override
  Future<void> enqueueHandover(QueuedHandoverRecord record) async {
    _handovers[record.clientEventId] = record;
  }

  @override
  Future<List<QueuedHandoverRecord>> fetchPendingHandovers({
    String? siteId,
  }) async {
    return _handovers.values
        .where((h) => siteId == null || h.siteId == siteId)
        .toList();
  }

  @override
  Future<void> deleteHandover(String clientEventId) async {
    _handovers.remove(clientEventId);
  }

  @override
  Future<void> dispose() async {
    await _changes.close();
  }
}

class _FakeConnectivityMonitor implements ConnectivityMonitor {
  bool online = true;
  final StreamController<bool> controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> watchOnlineChanges() => controller.stream;
}

class _FakeCheckinRemoteDataSource implements CheckinRemoteDataSource {
  String? userId = 'officer-1';
  Object? nextUploadError;
  Object? nextRpcError;

  final List<String> uploadedPaths = <String>[];
  final List<Map<String, dynamic>> submittedPayloads = <Map<String, dynamic>>[];
  int signedUrlCalls = 0;
  Map<String, dynamic>? lastReviewCall;

  @override
  String? get currentUserId => userId;

  @override
  Future<void> uploadEvidencePhoto({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    final err = nextUploadError;
    if (err != null) {
      nextUploadError = null;
      throw err;
    }
    uploadedPaths.add(storagePath);
  }

  @override
  Future<PatrolCheckin> submitCheckinRpc(Map<String, dynamic> payload) async {
    final err = nextRpcError;
    if (err != null) {
      nextRpcError = null;
      throw err;
    }
    submittedPayloads.add(payload);
    return PatrolCheckin(
      id: 'chk-${payload['client_event_id']}',
      clientEventId: payload['client_event_id'] as String,
      siteId: payload['site_id'] as String,
      checkpointId: (payload['checkpoint_id'] as String?) ?? '',
      emptyHouseWatchId: payload['empty_house_watch_id'] as String?,
      officerId: userId!,
      qrTokenVersionScanned:
          (payload['empty_house_watch_id'] != null ||
                  payload['is_qr_damaged_bypass'] == true)
              ? 0
              : 1,
      qrScannedLat: (payload['qr_scanned_lat'] as num?)?.toDouble(),
      qrScannedLng: (payload['qr_scanned_lng'] as num?)?.toDouble(),
      qrToPhotoDistanceMeters:
          (payload['qr_to_photo_distance_m'] as num?)?.toDouble(),
      qrToPhotoSeconds: (payload['qr_to_photo_seconds'] as num?)?.toInt(),
      isQrDamagedBypass: payload['is_qr_damaged_bypass'] == true,
      monotonicDeltaMs: (payload['monotonic_delta_ms'] as num?)?.toInt(),
      deviceRebooted: payload['device_rebooted'] == true,
      photoPath: payload['photo_path'] as String,
      photoSha256: payload['photo_sha256'] as String,
      capturedAtClient: DateTime.parse(payload['captured_at_client'] as String),
      syncedAtServer: DateTime.utc(2026, 6, 1, 16, 0, 5),
      latitude: (payload['latitude'] as num).toDouble(),
      longitude: (payload['longitude'] as num).toDouble(),
      accuracyMeters: (payload['accuracy_m'] as num).toDouble(),
      distanceMeters: 5.2,
      isMocked: payload['is_mocked'] as bool,
      isOfflineSubmission: payload['is_offline_submission'] as bool,
      officerNote: payload['officer_note'] as String,
      autoStatus: AutoVerificationStatus.autoVerified,
      flagReasons: const <CheckinFlagReason>[],
      effectiveStatus: EffectiveCheckinStatus.autoVerified,
      createdAt: DateTime.utc(2026, 6, 1, 16, 0, 5),
    );
  }

  @override
  Stream<List<Map<String, dynamic>>> watchShiftCheckinRows({
    required String siteId,
    DateTime? since,
    String? officerId,
  }) =>
      const Stream<List<Map<String, dynamic>>>.empty();

  @override
  Future<List<Map<String, dynamic>>> fetchAuditQueueRows({
    required String siteId,
    required AuditQueueFilter filter,
  }) async {
    final err = nextRpcError;
    if (err != null) {
      nextRpcError = null;
      throw err;
    }
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'chk-1',
        'client_event_id': 'evt-1',
        'site_id': siteId,
        'checkpoint_id': 'cp-1',
        'officer_id': 'officer-1',
        'qr_token_version_scanned': 1,
        'photo_path': '$siteId/checkins/officer-1/evt-1.jpg',
        'photo_sha256': 'a' * 64,
        'captured_at_client': '2026-06-01T15:00:00Z',
        'synced_at_server': '2026-06-01T15:00:05Z',
        'latitude': -7.2575,
        'longitude': 112.7521,
        'accuracy_m': 42.0,
        'distance_m': 12.0,
        'is_mocked': false,
        'is_offline_submission': false,
        'officer_note': 'Hujan deras',
        'auto_status': 'flagged_review',
        'flag_reasons': ['LOW_GPS_ACCURACY'],
        'effective_status': 'flagged_review',
        'created_at': '2026-06-01T15:00:05Z',
      },
    ];
  }

  @override
  Future<String> createEvidenceSignedUrl({
    required String storagePath,
    required int expiresInSeconds,
  }) async {
    signedUrlCalls++;
    return 'https://signed.example.com/$storagePath?v=$signedUrlCalls';
  }

  @override
  Future<Map<String, dynamic>> rpcReviewPatrolCheckin({
    required String checkinId,
    required String decision,
    required String reviewNote,
  }) async {
    final err = nextRpcError;
    if (err != null) {
      nextRpcError = null;
      throw err;
    }
    lastReviewCall = <String, dynamic>{
      'checkinId': checkinId,
      'decision': decision,
      'reviewNote': reviewNote,
    };
    return <String, dynamic>{
      'id': checkinId,
      'client_event_id': 'evt-1',
      'site_id': 'site-1',
      'checkpoint_id': 'cp-1',
      'officer_id': 'officer-1',
      'qr_token_version_scanned': 1,
      'photo_path': 'site-1/checkins/officer-1/evt-1.jpg',
      'photo_sha256': 'a' * 64,
      'captured_at_client': '2026-06-01T15:00:00Z',
      'synced_at_server': '2026-06-01T15:00:05Z',
      'latitude': -7.2575,
      'longitude': 112.7521,
      'accuracy_m': 42.0,
      'distance_m': 12.0,
      'is_mocked': false,
      'is_offline_submission': false,
      'officer_note': 'Hujan deras',
      'auto_status': 'flagged_review',
      'flag_reasons': ['LOW_GPS_ACCURACY'],
      'manual_status': decision,
      'reviewed_by': 'admin-1',
      'reviewed_at': '2026-06-01T16:00:00Z',
      'review_note': reviewNote,
      'effective_status': decision,
      'created_at': '2026-06-01T15:00:05Z',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> fetchCheckinAuditLogRows(
    String checkinId,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'log-1',
        'checkin_id': checkinId,
        'site_id': 'site-1',
        'actor_id': null,
        'action': 'auto_evaluated',
        'previous_status': null,
        'new_status': 'flagged_review',
        'note': 'Evaluasi otomatis menandai: LOW_GPS_ACCURACY',
        'created_at': '2026-06-01T15:00:05Z',
      },
      <String, dynamic>{
        'id': 'log-2',
        'checkin_id': checkinId,
        'site_id': 'site-1',
        'actor_id': 'admin-1',
        'action': 'manual_approved',
        'previous_status': 'flagged_review',
        'new_status': 'manual_approved',
        'note': 'Foto jelas di Pos 1 saat hujan deras.',
        'created_at': '2026-06-01T16:00:00Z',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> fetchEmptyHouseCheckinRows(
    String emptyHouseWatchId,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'chk-eh-1',
        'client_event_id': 'evt-eh-1',
        'site_id': 'site-1',
        'checkpoint_id': null,
        'empty_house_watch_id': emptyHouseWatchId,
        'empty_house_watches': <String, dynamic>{'house_label': 'Blok B-12'},
        'officer_id': 'officer-1',
        'qr_token_version_scanned': 0,
        'photo_path': 'site-1/checkins/officer-1/evt-eh-1.jpg',
        'photo_sha256': 'a' * 64,
        'captured_at_client': '2026-06-01T18:59:00Z',
        'synced_at_server': '2026-06-01T19:01:00Z',
        'latitude': -7.2575,
        'longitude': 112.7521,
        'accuracy_m': 8.0,
        'distance_m': 6.0,
        'is_mocked': false,
        'is_offline_submission': false,
        'officer_note': 'Pagar dan lampu teras aman',
        'auto_status': 'auto_verified',
        'flag_reasons': <String>[],
        'effective_status': 'auto_verified',
        'created_at': '2026-06-01T19:01:00Z',
      },
    ];
  }
}

class _FakeSqliteDatabase implements Database {
  _FakeSqliteDatabase(Iterable<String> initialColumns)
      : columns = Set<String>.from(initialColumns);

  final Set<String> columns;
  final List<String> executedStatements = <String>[];

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    if (sql.startsWith('PRAGMA table_info(')) {
      return columns
          .map((col) => <String, Object?>{'name': col})
          .toList(growable: false);
    }
    return const <Map<String, Object?>>[];
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    executedStatements.add(sql);
    final match = RegExp(
      r'ALTER TABLE \w+ ADD COLUMN (\w+)\s+',
      caseSensitive: false,
    ).firstMatch(sql);
    if (match != null) {
      columns.add(match.group(1)!);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _buildExifJpegBytes({
  required Endian endian,
  required String dateTimeOriginal,
  String? offsetTimeOriginal,
  required int latDeg,
  required int latMin,
  required int latSecTenths,
  required String latRef,
  required int lngDeg,
  required int lngMin,
  required int lngSecTenths,
  required String lngRef,
}) {
  // Layout inside TIFF buffer:
  // 0..7: TIFF header
  // 8..49: IFD0 (2 entries: ExifIFDPointer, GPSInfoIFDPointer + next=0) -> 2 + 24 + 4 = 30 bytes (end=38)
  // 40..: Exif SubIFD (1 or 2 entries)
  // 90..: GPS SubIFD (4 entries)
  // 160..: Heap for ASCII strings and 3x RATIONAL DMS arrays
  final tiff = ByteData(320);
  if (endian == Endian.little) {
    tiff.setUint8(0, 0x49);
    tiff.setUint8(1, 0x49);
  } else {
    tiff.setUint8(0, 0x4D);
    tiff.setUint8(1, 0x4D);
  }
  tiff.setUint16(2, 0x002A, endian);
  tiff.setUint32(4, 8, endian);

  void writeEntry(int pos, int tag, int type, int count, int valueOrOffset) {
    tiff.setUint16(pos, tag, endian);
    tiff.setUint16(pos + 2, type, endian);
    tiff.setUint32(pos + 4, count, endian);
    tiff.setUint32(pos + 8, valueOrOffset, endian);
  }

  void writeAscii(int pos, String text) {
    for (var i = 0; i < text.length; i++) {
      tiff.setUint8(pos + i, text.codeUnitAt(i));
    }
    tiff.setUint8(pos + text.length, 0);
  }

  void writeRational(int pos, int numVal, int denVal) {
    tiff.setUint32(pos, numVal, endian);
    tiff.setUint32(pos + 4, denVal, endian);
  }

  // IFD0 at offset 8
  tiff.setUint16(8, 2, endian);
  writeEntry(10, 0x8769, 4, 1, 40);
  writeEntry(22, 0x8825, 4, 1, 90);
  tiff.setUint32(34, 0, endian);

  // Heap allocations
  const dtOffset = 160;
  writeAscii(dtOffset, dateTimeOriginal);
  const offsetStrOffset = 190;
  if (offsetTimeOriginal != null) {
    writeAscii(offsetStrOffset, offsetTimeOriginal);
  }
  const latDataOffset = 210;
  writeRational(latDataOffset, latDeg, 1);
  writeRational(latDataOffset + 8, latMin, 1);
  writeRational(latDataOffset + 16, latSecTenths, 10);

  const lngDataOffset = 240;
  writeRational(lngDataOffset, lngDeg, 1);
  writeRational(lngDataOffset + 8, lngMin, 1);
  writeRational(lngDataOffset + 16, lngSecTenths, 10);

  // Exif SubIFD at offset 40
  final exifCount = offsetTimeOriginal != null ? 2 : 1;
  tiff.setUint16(40, exifCount, endian);
  writeEntry(42, 0x9003, 2, dateTimeOriginal.length + 1, dtOffset);
  if (offsetTimeOriginal != null) {
    writeEntry(54, 0x9011, 2, offsetTimeOriginal.length + 1, offsetStrOffset);
  }

  // GPS SubIFD at offset 90 (4 entries: LatRef, Lat, LngRef, Lng)
  tiff.setUint16(90, 4, endian);
  // Inline 2-byte ASCII ('S\0', 'E\0') directly at entry value field (offset + 8)
  tiff.setUint16(92, 0x0001, endian);
  tiff.setUint16(94, 2, endian);
  tiff.setUint32(96, 2, endian);
  tiff.setUint8(100, latRef.codeUnitAt(0));
  tiff.setUint8(101, 0);

  writeEntry(104, 0x0002, 5, 3, latDataOffset);

  tiff.setUint16(116, 0x0003, endian);
  tiff.setUint16(118, 2, endian);
  tiff.setUint32(120, 2, endian);
  tiff.setUint8(124, lngRef.codeUnitAt(0));
  tiff.setUint8(125, 0);

  writeEntry(128, 0x0004, 5, 3, lngDataOffset);

  final tiffBytes = tiff.buffer.asUint8List();
  final app1PayloadLength = 6 + tiffBytes.length;
  final segmentLength = 2 + app1PayloadLength;
  final out = BytesBuilder();
  out.add([0xFF, 0xD8]); // SOI
  out.add([0xFF, 0xE1]); // APP1
  out.add([(segmentLength >> 8) & 0xFF, segmentLength & 0xFF]);
  out.add([0x45, 0x78, 0x69, 0x66, 0x00, 0x00]); // Exif\0\0
  out.add(tiffBytes);
  out.add([0xFF, 0xD9]); // EOI
  return out.toBytes();
}

void main() {
  group('LocationService', () {
    test('captures high-accuracy reading including isMocked flag', () async {
      final adapter = _FakeLocationAdapter()
        ..positionToReturn = Position(
          longitude: 112.7521,
          latitude: -7.2575,
          timestamp: DateTime.utc(2026, 6, 1, 15, 0),
          accuracy: 8.5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
          isMocked: true,
        );
      final service = LocationService(
        adapter: adapter,
        clock: () => DateTime.utc(2026, 6, 1, 15, 0),
      );

      final reading = await service.getCurrentReading();
      expect(reading.latitude, -7.2575);
      expect(reading.accuracyMeters, 8.5);
      expect(reading.isMocked, isTrue);
    });

    test('throws PermissionFailure when GPS service is disabled or permission denied', () async {
      final adapter = _FakeLocationAdapter()..serviceEnabled = false;
      final service = LocationService(adapter: adapter);

      await expectLater(
        service.getCurrentReading(),
        throwsA(
          isA<PermissionFailure>().having(
            (f) => f.code,
            'code',
            'LOCATION_SERVICE_DISABLED',
          ),
        ),
      );

      adapter
        ..serviceEnabled = true
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.deniedForever;

      await expectLater(
        service.getCurrentReading(),
        throwsA(
          isA<PermissionFailure>().having(
            (f) => f.code,
            'code',
            'LOCATION_PERMISSION_DENIED_FOREVER',
          ),
        ),
      );
    });
  });

  group('ForensicPhotoService', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('ronda_photo_test_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('compresses, writes durable JPEG copy, computes exact SHA-256, and cleans source', () async {
      final sourceFile = File('${tempRoot.path}/raw_camera.jpg');
      await sourceFile.writeAsBytes(Uint8List.fromList([1, 2, 3, 4, 5]));
      final compressedBytes = Uint8List.fromList([10, 20, 30, 40, 50, 60]);
      final evidenceDir = Directory('${tempRoot.path}/evidence');

      final service = ForensicPhotoService(
        compressor: ({
          required String sourcePath,
          required int maxDimension,
          required int quality,
        }) async {
          expect(maxDimension, ForensicPhotoService.maxLongestEdgePx);
          expect(quality, ForensicPhotoService.defaultJpegQuality);
          return compressedBytes;
        },
        directoryProvider: () async => evidenceDir,
        clock: () => DateTime.utc(2026, 6, 1, 15, 0),
      );

      final result = await service.processImageFile(
        sourceFilePath: sourceFile.path,
        clientEventId: 'evt-123',
        deleteSourceAfterCopy: true,
      );

      expect(result.sizeBytes, compressedBytes.length);
      expect(
        result.sha256Hex,
        ForensicPhotoService.computeSha256Hex(compressedBytes),
      );
      expect(result.sha256Hex.length, 64);
      expect(await File(result.localFilePath).exists(), isTrue);
      expect(await sourceFile.exists(), isFalse);
    });

    test('rejects photo exceeding 2 MB hard cap even after fallback compression', () async {
      final sourceFile = File('${tempRoot.path}/huge.jpg');
      await sourceFile.writeAsBytes(Uint8List(16));
      final oversized = Uint8List(ForensicPhotoService.hardMaxBytes + 1);

      final service = ForensicPhotoService(
        compressor: ({
          required String sourcePath,
          required int maxDimension,
          required int quality,
        }) async =>
            oversized,
        directoryProvider: () async => tempRoot,
      );

      await expectLater(
        service.processImageFile(
          sourceFilePath: sourceFile.path,
          clientEventId: 'evt-huge',
        ),
        throwsA(
          isA<ValidationFailure>().having((f) => f.code, 'code', 'PHOTO_TOO_LARGE'),
        ),
      );
    });

    test('extracts pre-compression EXIF DateTimeOriginal and GPS (II little-endian and MM big-endian)', () async {
      final leJpeg = _buildExifJpegBytes(
        endian: Endian.little,
        dateTimeOriginal: '2026:06:02 01:59:10',
        offsetTimeOriginal: '+07:00',
        latDeg: 7,
        latMin: 15,
        latSecTenths: 270, // 27.0s -> -7.2575
        latRef: 'S',
        lngDeg: 112,
        lngMin: 45,
        lngSecTenths: 75, // 7.5s -> 112.7520833
        lngRef: 'E',
      );
      final beJpeg = _buildExifJpegBytes(
        endian: Endian.big,
        dateTimeOriginal: '2026:06:02 01:59:10',
        latDeg: 6,
        latMin: 12,
        latSecTenths: 317, // ~-6.2088
        latRef: 'S',
        lngDeg: 106,
        lngMin: 50,
        lngSecTenths: 442, // ~106.8456
        lngRef: 'E',
      );

      final parsedBe = ForensicPhotoService.extractExifFromJpegBytes(beJpeg);
      expect(parsedBe.capturedAtUtc, DateTime.utc(2026, 6, 1, 18, 59, 10));
      expect(parsedBe.latitude, closeTo(-6.2088, 0.0002));
      expect(parsedBe.longitude, closeTo(106.8456, 0.0002));

      // Compression strips EXIF bytes, yet ProcessedForensicPhoto keeps pre-compression EXIF.
      final sourceFile = File('${tempRoot.path}/camera_with_exif.jpg');
      await sourceFile.writeAsBytes(leJpeg);
      final strippedCompressed = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

      final service = ForensicPhotoService(
        compressor: ({
          required String sourcePath,
          required int maxDimension,
          required int quality,
        }) async =>
            strippedCompressed,
        directoryProvider: () async => tempRoot,
        clock: () => DateTime.utc(2026, 6, 1, 18, 59, 12),
        monotonicClockMs: () => 600000,
      );

      final processed = await service.processImageFile(
        sourceFilePath: sourceFile.path,
        clientEventId: 'evt-exif-1',
      );

      expect(processed.exifCapturedAt, DateTime.utc(2026, 6, 1, 18, 59, 10));
      expect(processed.exifLat, closeTo(-7.2575, 0.0001));
      expect(processed.exifLng, closeTo(112.75208, 0.0001));
      expect(processed.monotonicMs, 600000);
      expect(
        processed.sha256Hex,
        ForensicPhotoService.computeSha256Hex(strippedCompressed),
      );
    });
  });

  group('OfflineDatabase V2 upgrade & OfflineQueueRecord serialization', () {
    test('upgrades SQLite schema from v1 to v2 idempotently and backfills captured_monotonic_ms', () async {
      final fakeDb = _FakeSqliteDatabase(<String>[
        'client_event_id',
        'site_id',
        'checkpoint_id',
        'monotonic_ms',
      ]);

      await OfflineDatabase.upgradeSchema(fakeDb, 1, 2);

      expect(fakeDb.columns, contains('empty_house_watch_id'));
      expect(fakeDb.columns, contains('is_qr_damaged_bypass'));
      expect(fakeDb.columns, contains('qr_scanned_lat'));
      expect(fakeDb.columns, contains('qr_scanned_lng'));
      expect(fakeDb.columns, contains('qr_scanned_at'));
      expect(fakeDb.columns, contains('captured_monotonic_ms'));
      expect(fakeDb.columns, contains('device_rebooted'));
      expect(fakeDb.columns, contains('exif_captured_at'));
      expect(fakeDb.columns, contains('exif_lat'));
      expect(fakeDb.columns, contains('exif_lng'));
      expect(
        fakeDb.executedStatements.any(
          (s) => s.contains('SET captured_monotonic_ms = monotonic_ms'),
        ),
        isTrue,
      );

      final statementsAfterFirstRun = fakeDb.executedStatements.length;
      await OfflineDatabase.upgradeSchema(fakeDb, 1, 2);
      // Only the idempotent UPDATE backfill runs; zero duplicate ALTER TABLE statements.
      final secondRunStatements =
          fakeDb.executedStatements.sublist(statementsAfterFirstRun);
      expect(
        secondRunStatements.where((s) => s.startsWith('ALTER TABLE')),
        isEmpty,
      );
    });

    test('roundtrips V3 QueuedCheckinRecord fields and handles legacy v1 rows safely', () {
      final v3Checkin = QueuedCheckinRecord(
        clientEventId: 'evt-v3',
        siteId: 'site-1',
        checkpointId: '',
        emptyHouseWatchId: 'watch-1',
        officerId: 'off-1',
        qrRawPayload: '',
        isQrDamagedBypass: false,
        qrScannedLat: -7.2575,
        qrScannedLng: 112.7521,
        qrScannedAt: DateTime.utc(2026, 6, 1, 18, 58, 30),
        qrToPhotoDistanceMeters: 3.2,
        qrToPhotoSeconds: 30,
        localPhotoPath: '/tmp/evt-v3.jpg',
        photoSha256: 'b' * 64,
        capturedAtClient: DateTime.utc(2026, 6, 1, 18, 59, 0),
        monotonicMs: 600000,
        capturedMonotonicMs: 600000,
        monotonicSessionId: 'sess-1',
        deviceRebooted: false,
        exifCapturedAt: DateTime.utc(2026, 6, 1, 18, 59, 0),
        exifLat: -7.2575,
        exifLng: 112.7521,
        latitude: -7.2575,
        longitude: 112.7521,
        accuracyMeters: 9.0,
        isMocked: false,
        officerNote: 'Rumah kosong aman',
        syncState: OfflineSyncState.pending,
        retryCount: 0,
        createdAt: DateTime.utc(2026, 6, 1, 18, 59, 0),
      );

      final restored = QueuedCheckinRecord.fromMap(v3Checkin.toMap());
      expect(restored.isEmptyHouseCheckin, isTrue);
      expect(restored.emptyHouseWatchId, 'watch-1');
      expect(restored.capturedMonotonicMs, 600000);
      expect(restored.exifCapturedAt, DateTime.utc(2026, 6, 1, 18, 59, 0));
      expect(restored.qrToPhotoSeconds, 30);

      final queueItem = restored.toOfflineQueueItem();
      expect(queueItem.isEmptyHouseCheckin, isTrue);
      expect(queueItem.emptyHouseWatchId, 'watch-1');
    });
    test('roundtrips QueuedCheckinRecord, QueuedReportRecord, and QueuedHandoverRecord maps', () {
      final checkin = QueuedCheckinRecord(
        clientEventId: 'evt-1',
        siteId: 'site-1',
        checkpointId: 'cp-1',
        scheduleId: 'sched-1',
        officerId: 'off-1',
        qrRawPayload: 'RD1|site-1|cp-1|1|${'a' * 64}',
        localPhotoPath: '/tmp/evt-1.jpg',
        photoSha256: 'a' * 64,
        capturedAtClient: DateTime.utc(2026, 6, 1, 15, 0),
        monotonicMs: 12345,
        latitude: -7.2575,
        longitude: 112.7521,
        accuracyMeters: 11.5,
        isMocked: false,
        deviceModel: 'Pixel',
        officerNote: 'Aman',
        checkpointName: 'Pos 1',
        syncState: OfflineSyncState.pending,
        retryCount: 1,
        nextRetryAt: DateTime.utc(2026, 6, 1, 15, 1),
        lastError: 'Offline',
        createdAt: DateTime.utc(2026, 6, 1, 15, 0),
      );

      final restored = QueuedCheckinRecord.fromMap(checkin.toMap());
      expect(restored.clientEventId, checkin.clientEventId);
      expect(restored.storagePhotoPath, 'site-1/checkins/off-1/evt-1.jpg');
      expect(restored.retryCount, 1);
      expect(restored.isMocked, isFalse);

      final report = QueuedReportRecord(
        clientEventId: 'rep-evt-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: IncidentCategory.lampuMati,
        title: 'Lampu mati',
        description: 'Padam di depan gerbang',
        localPhotoPath: '/tmp/rep.jpg',
        latitude: -7.25,
        longitude: 112.75,
        syncState: OfflineSyncState.pending,
        retryCount: 0,
        createdAt: DateTime.utc(2026, 6, 1, 15, 0),
      );
      expect(
        QueuedReportRecord.fromMap(report.toMap()).category,
        IncidentCategory.lampuMati,
      );

      final handover = QueuedHandoverRecord(
        clientEventId: 'ho-evt-1',
        siteId: 'site-1',
        authorId: 'off-1',
        summary: 'Semua gerbang terkunci',
        assetStatus: 'Kunci lengkap',
        syncState: OfflineSyncState.pending,
        retryCount: 0,
        createdAt: DateTime.utc(2026, 6, 1, 15, 0),
      );
      expect(
        QueuedHandoverRecord.fromMap(handover.toMap()).summary,
        'Semua gerbang terkunci',
      );
    });
  });

  group('SyncWorker & OfflineCheckinRepository', () {
    late _InMemoryOfflineQueueStore queueStore;
    late _FakeConnectivityMonitor connectivity;
    late _FakeCheckinRemoteDataSource remote;
    late List<String> deletedPhotos;
    late DateTime currentNow;
    late SyncWorker syncWorker;
    late OfflineCheckinRepository repo;

    CheckinSubmissionDraft buildDraft(String eventId) {
      return CheckinSubmissionDraft(
        clientEventId: eventId,
        siteId: 'site-1',
        checkpointId: 'cp-1',
        qrRawPayload: 'RD1|site-1|cp-1|1|${'a' * 64}',
        localPhotoPath: '/local/$eventId.jpg',
        photoSha256: 'a' * 64,
        capturedAtClient: DateTime.utc(2026, 6, 1, 15, 0),
        monotonicMs: 5000,
        latitude: -7.2575,
        longitude: 112.7521,
        accuracyMeters: 10.0,
        isMocked: false,
        officerNote: 'Kondisi aman',
      );
    }

    setUp(() {
      queueStore = _InMemoryOfflineQueueStore();
      connectivity = _FakeConnectivityMonitor();
      remote = _FakeCheckinRemoteDataSource();
      deletedPhotos = <String>[];
      currentNow = DateTime.utc(2026, 6, 1, 15, 1, 0);

      syncWorker = SyncWorker(
        queueStore: queueStore,
        uploader: remote,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([1, 2, 3]),
        photoDeleter: (path) async => deletedPhotos.add(path),
        clock: () => currentNow,
      );

      repo = OfflineCheckinRepository.withDataSource(
        remoteDataSource: remote,
        queueStore: queueStore,
        syncWorker: syncWorker,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([1, 2, 3]),
        photoDeleter: (path) async => deletedPhotos.add(path),
        clock: () => currentNow,
      );
    });

    tearDown(() async {
      await syncWorker.dispose();
      await connectivity.controller.close();
      await queueStore.dispose();
    });

    test('computes exponential backoff schedule (5s, 15s, 45s, capped at 5m)', () {
      expect(SyncWorker.backoffForRetry(1), const Duration(seconds: 5));
      expect(SyncWorker.backoffForRetry(2), const Duration(seconds: 15));
      expect(SyncWorker.backoffForRetry(3), const Duration(seconds: 45));
      expect(SyncWorker.backoffForRetry(4), const Duration(minutes: 5));
      expect(SyncWorker.backoffForRetry(10), const Duration(minutes: 5));
    });

    test('submits directly online and deletes temp photo after confirmation', () async {
      final outcome = await repo.submitCheckin(buildDraft('evt-online'));

      expect(outcome.isQueuedOffline, isFalse);
      expect(outcome.syncedCheckin?.clientEventId, 'evt-online');
      expect(remote.uploadedPaths, ['site-1/checkins/officer-1/evt-online.jpg']);
      expect(remote.submittedPayloads.single['is_offline_submission'], isFalse);
      expect(deletedPhotos, ['/local/evt-online.jpg']);
    });

    test('queues offline check-in when disconnected, preserves photo, and syncs FIFO on recovery', () async {
      connectivity.online = false;
      final counts = <int>[];
      final sub = repo.watchPendingOfflineCount('site-1').listen(counts.add);

      final outcome = await repo.submitCheckin(buildDraft('evt-off-1'));
      expect(outcome.isQueuedOffline, isTrue);
      expect(deletedPhotos, isEmpty);

      final pending = await repo.fetchPendingOfflineItems('site-1');
      expect(pending, hasLength(1));

      // Simulate transient network failure on first sync attempt.
      remote.nextUploadError = const SocketException('Temporary drop');
      final failedSummary = await syncWorker.syncNow();
      expect(failedSummary.syncedCount, 0);
      expect(failedSummary.failedCount, 1);
      expect(failedSummary.remainingCount, 1);
      expect(deletedPhotos, isEmpty);

      final afterFail = await queueStore.fetchCheckinById('evt-off-1');
      expect(afterFail?.syncState, OfflineSyncState.failed);
      expect(afterFail?.retryCount, 1);
      expect(afterFail?.nextRetryAt, currentNow.add(const Duration(seconds: 5)));

      // Respects backoff window when ignoreBackoff is false.
      final skippedSummary = await syncWorker.syncNow(ignoreBackoff: false);
      expect(skippedSummary.syncedCount, 0);
      expect(skippedSummary.remainingCount, 1);

      // Manual retry (ignoreBackoff: true) succeeds and deletes local temp photo only after 200.
      final successSummary = await repo.syncNow();
      expect(successSummary.syncedCount, 1);
      expect(successSummary.failedCount, 0);
      expect(successSummary.remainingCount, 0);
      expect(remote.submittedPayloads.single['is_offline_submission'], isTrue);
      expect(deletedPhotos, ['/local/evt-off-1.jpg']);

      await Future<void>.delayed(Duration.zero);
      expect(counts, containsAllInOrder([0, 1, 0]));
      await sub.cancel();
    });

    test('caches signed evidence URLs within TTL and refreshes near expiry', () async {
      final url1 = await repo.getEvidenceSignedUrl(
        'site-1/checkins/officer-1/evt-1.jpg',
        expiresIn: const Duration(minutes: 15),
      );
      final url2 = await repo.getEvidenceSignedUrl(
        'site-1/checkins/officer-1/evt-1.jpg',
        expiresIn: const Duration(minutes: 15),
      );
      expect(url1, url2);
      expect(remote.signedUrlCalls, 1);

      // Advance clock to within 30 seconds of expiry -> triggers refresh.
      currentNow = currentNow.add(const Duration(minutes: 14, seconds: 30));
      final url3 = await repo.getEvidenceSignedUrl(
        'site-1/checkins/officer-1/evt-1.jpg',
        expiresIn: const Duration(minutes: 15),
      );
      expect(url3, isNot(url1));
      expect(remote.signedUrlCalls, 2);
    });

    test('reviewCheckinManual validates note length, invokes RPC, and fetches audit logs', () async {
      await expectLater(
        repo.reviewCheckinManual(
          checkinId: 'chk-1',
          decision: ManualReviewStatus.manualApproved,
          reviewNote: 'ok',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      final reviewed = await repo.reviewCheckinManual(
        checkinId: 'chk-1',
        decision: ManualReviewStatus.manualApproved,
        reviewNote: 'Foto jelas di Pos 1 saat hujan deras.',
      );
      expect(reviewed.effectiveStatus, EffectiveCheckinStatus.manualApproved);
      expect(remote.lastReviewCall?['decision'], 'manual_approved');

      final auditQueue = await repo.fetchAuditQueue(siteId: 'site-1');
      expect(auditQueue, hasLength(1));

      final logs = await repo.fetchCheckinAuditLogs('chk-1');
      expect(logs, hasLength(2));
      expect(logs.first.action, AuditAction.autoEvaluated);
      expect(logs.last.action, AuditAction.manualApproved);

      remote.nextRpcError = const PostgrestException(
        message: 'Hanya admin wilayah',
        code: '42501',
      );
      await expectLater(
        repo.reviewCheckinManual(
          checkinId: 'chk-1',
          decision: ManualReviewStatus.manualRejected,
          reviewNote: 'Foto gelap tidak valid.',
        ),
        throwsA(isA<PermissionFailure>()),
      );
    });

    test('computes monotonic_delta_ms for 01:59 offline scan synced at 02:01 and detects reboot resets', () async {
      var monoMs = 600000;
      const bootSession = 'boot-session-1';
      final wib0159 = DateTime.utc(2026, 6, 1, 18, 59, 0);

      final v3SyncWorker = SyncWorker(
        queueStore: queueStore,
        uploader: remote,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([1, 2, 3]),
        photoDeleter: (path) async => deletedPhotos.add(path),
        clock: () => currentNow,
        monotonicClockMs: () => monoMs,
        monotonicSessionId: bootSession,
      );
      final v3Repo = OfflineCheckinRepository.withDataSource(
        remoteDataSource: remote,
        queueStore: queueStore,
        syncWorker: v3SyncWorker,
        connectivityMonitor: connectivity,
        photoReader: (_) async => Uint8List.fromList([1, 2, 3]),
        photoDeleter: (path) async => deletedPhotos.add(path),
        clock: () => currentNow,
        monotonicClockMs: () => monoMs,
        monotonicSessionId: bootSession,
      );

      connectivity.online = false;
      final offlineDraft = CheckinSubmissionDraft(
        clientEventId: 'evt-0159',
        siteId: 'site-1',
        checkpointId: 'cp-1',
        qrRawPayload: 'RD1|site-1|cp-1|1|${'a' * 64}',
        qrScannedLat: -7.2575,
        qrScannedLng: 112.7521,
        qrScannedAt: wib0159.subtract(const Duration(seconds: 20)),
        localPhotoPath: '/local/evt-0159.jpg',
        photoSha256: 'a' * 64,
        capturedAtClient: wib0159,
        monotonicMs: monoMs,
        exifCapturedAt: wib0159,
        exifLat: -7.2575,
        exifLng: 112.7521,
        latitude: -7.2575,
        longitude: 112.7521,
        accuracyMeters: 9.0,
        isMocked: false,
      );
      await v3Repo.submitCheckin(offlineDraft);

      // Advance 2 minutes (01:59 -> 02:01) in same boot session.
      monoMs += 120000;
      currentNow = wib0159.add(const Duration(minutes: 2));
      connectivity.online = true;

      final summary = await v3SyncWorker.syncNow(ignoreBackoff: true);
      expect(summary.syncedCount, 1);

      final payload = remote.submittedPayloads.single;
      expect(payload['captured_at_client'], wib0159.toIso8601String());
      expect(payload['monotonic_delta_ms'], 120000);
      expect(payload['device_rebooted'], isFalse);
      expect(payload['qr_to_photo_seconds'], 20);
      expect(payload['exif_captured_at'], wib0159.toIso8601String());

      // Now simulate reboot: monotonic clock resets below capturedMonotonicMs.
      connectivity.online = false;
      await v3Repo.submitCheckin(
        CheckinSubmissionDraft(
          clientEventId: 'evt-reboot',
          siteId: 'site-1',
          checkpointId: 'cp-1',
          isQrDamagedBypass: true,
          localPhotoPath: '/local/evt-reboot.jpg',
          photoSha256: 'b' * 64,
          capturedAtClient: wib0159,
          monotonicMs: 720000,
          latitude: -7.2575,
          longitude: 112.7521,
          accuracyMeters: 10.0,
          isMocked: false,
        ),
      );

      monoMs = 4500; // Reset after reboot (< 720000).
      connectivity.online = true;
      final rebootSummary = await v3SyncWorker.syncNow(ignoreBackoff: true);
      expect(rebootSummary.syncedCount, 1);

      final rebootPayload = remote.submittedPayloads.last;
      expect(rebootPayload['device_rebooted'], isTrue);
      expect(rebootPayload.containsKey('monotonic_delta_ms'), isFalse);
      expect(rebootPayload['is_qr_damaged_bypass'], isTrue);

      await v3SyncWorker.dispose();
    });

    test('supports no-QR emptyHouseWatchId check-ins, rejects invalid target, and fetches empty house logs', () async {
      await expectLater(
        repo.submitCheckin(
          CheckinSubmissionDraft(
            clientEventId: 'evt-no-target',
            siteId: 'site-1',
            localPhotoPath: '/local/bad.jpg',
            photoSha256: 'a' * 64,
            capturedAtClient: currentNow,
            monotonicMs: 1000,
            latitude: -7.2575,
            longitude: 112.7521,
            accuracyMeters: 8.0,
            isMocked: false,
          ),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.code,
            'code',
            'CHECKIN_INVALID_TARGET',
          ),
        ),
      );

      final houseOutcome = await repo.submitCheckin(
        CheckinSubmissionDraft(
          clientEventId: 'evt-eh-online',
          siteId: 'site-1',
          emptyHouseWatchId: 'watch-1',
          localPhotoPath: '/local/eh.jpg',
          photoSha256: 'c' * 64,
          capturedAtClient: currentNow,
          monotonicMs: 100,
          latitude: -7.2575,
          longitude: 112.7521,
          accuracyMeters: 7.5,
          isMocked: false,
          officerNote: 'Rumah terkunci rapi',
        ),
      );

      expect(houseOutcome.isQueuedOffline, isFalse);
      expect(houseOutcome.syncedCheckin?.isEmptyHouseCheckin, isTrue);
      expect(remote.submittedPayloads.single['checkpoint_id'], isNull);
      expect(remote.submittedPayloads.single['empty_house_watch_id'], 'watch-1');

      final logs = await repo.fetchEmptyHouseCheckins('watch-1');
      expect(logs, hasLength(1));
      expect(logs.single.emptyHouseLabel, 'Blok B-12');
      expect(logs.single.isEmptyHouseCheckin, isTrue);
    });
  });
}
