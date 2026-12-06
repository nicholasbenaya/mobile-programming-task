import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

Checkpoint _checkpoint({
  String id = 'cp-1',
  String code = 'POS-01',
  String name = 'Pos Gerbang Utama',
}) => Checkpoint(
  id: id,
  siteId: 'site-1',
  code: code,
  name: name,
  description: 'Pos pemeriksaan utama',
  latitude: -7.28251,
  longitude: 112.79548,
  radiusMeters: 30,
  sortOrder: 1,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 4, 1),
);

PatrolCheckin _verifiedCheckin({
  required String id,
  required String checkpointId,
  required String officerId,
  required DateTime capturedAtUtc,
}) => PatrolCheckin(
  id: id,
  clientEventId: 'evt-$id',
  siteId: 'site-1',
  checkpointId: checkpointId,
  officerId: officerId,
  qrTokenVersionScanned: 1,
  photoPath: 'site-1/checkins/$officerId/$id.jpg',
  photoSha256: 'a' * 64,
  capturedAtClient: capturedAtUtc,
  syncedAtServer: capturedAtUtc,
  latitude: -7.28251,
  longitude: 112.79548,
  accuracyMeters: 10.0,
  distanceMeters: 4.0,
  isMocked: false,
  isOfflineSubmission: false,
  officerNote: '',
  autoStatus: AutoVerificationStatus.autoVerified,
  flagReasons: const <CheckinFlagReason>[],
  effectiveStatus: EffectiveCheckinStatus.autoVerified,
  createdAt: capturedAtUtc,
);

void main() {
  group('collectiveCheckpointStatusLabel self vs peer distinction', () {
    test('returns Selesai for Officer A (self) and Selesai oleh rekan for Officer B (peer)', () {
      // 01:15 WIB == 18:15 UTC (previous calendar day), inside peak night round 01:00-01:59 WIB.
      final nowUtc = DateTime.utc(2026, 4, 21, 18, 15);
      final cp1 = _checkpoint(id: 'cp-1', code: 'POS-01');
      final cp2 = _checkpoint(id: 'cp-2', code: 'POS-02', name: 'Pos Timur');
      final window = PatrolRoundEngine.resolveWindowForTimestamp(
        timestamp: nowUtc,
      );
      final evaluation = PatrolRoundEngine.evaluateWindow(
        window: window,
        checkpoints: [cp1, cp2],
        checkins: [
          _verifiedCheckin(
            id: 'chk-a',
            checkpointId: 'cp-1',
            officerId: 'officer-a',
            capturedAtUtc: nowUtc.subtract(const Duration(minutes: 5)),
          ),
        ],
        nowUtc: nowUtc,
      );

      expect(evaluation.verifiedCheckpointIds, contains('cp-1'));
      expect(evaluation.isCheckpointVerifiedBy('cp-1', 'officer-a'), isTrue);
      expect(evaluation.isCheckpointVerifiedBy('cp-1', 'officer-b'), isFalse);

      // Officer A scanned cp-1 -> must see 'Selesai' on own device.
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.verified,
          role: SiteRole.officer,
          verifiedInCurrentRound: true,
          verifiedByCurrentUser: evaluation.isCheckpointVerifiedBy(
            'cp-1',
            'officer-a',
          ),
        ),
        'Selesai',
      );

      // Officer B did not scan cp-1 -> must see 'Selesai oleh rekan'.
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.verified,
          role: SiteRole.officer,
          verifiedInCurrentRound: true,
          verifiedByCurrentUser: evaluation.isCheckpointVerifiedBy(
            'cp-1',
            'officer-b',
          ),
        ),
        'Selesai oleh rekan',
      );
    });

    test('always returns Selesai for Admin and Resident regardless of verifiedByCurrentUser', () {
      for (final role in const [SiteRole.admin, SiteRole.resident]) {
        expect(
          collectiveCheckpointStatusLabel(
            CheckpointVisualStatus.verified,
            role: role,
            verifiedInCurrentRound: true,
            verifiedByCurrentUser: false,
          ),
          'Selesai',
        );
        expect(
          collectiveCheckpointStatusLabel(
            CheckpointVisualStatus.verified,
            role: role,
            verifiedInCurrentRound: true,
            verifiedByCurrentUser: true,
          ),
          'Selesai',
        );
      }
    });

    test('handles non-current-round verified and non-verified statuses cleanly', () {
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.verified,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
          verifiedByCurrentUser: false,
        ),
        'Selesai',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.activeWindow,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
        ),
        'Aktif',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.missed,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
        ),
        'Terlewat',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.upcoming,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
        ),
        'Mendatang',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.inactive,
          role: SiteRole.admin,
          verifiedInCurrentRound: false,
        ),
        'Nonaktif',
      );
    });
  });

  group('lastKnownLocationProvider persistence across auto-dispose', () {
    test(
      'retains accurate LocationReading after liveLocationProvider auto-disposes',
      () async {
        final adapter = _FakeLocationAdapter(
          initialPosition: _makePosition(
            latitude: -6.91474,
            longitude: 107.60981,
            accuracy: 7.5,
          ),
          streamPosition: _makePosition(
            latitude: -6.91512,
            longitude: 107.61045,
            accuracy: 6.2,
          ),
        );
        final service = LocationService(adapter: adapter);
        final container = ProviderContainer(
          overrides: [locationServiceProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        expect(container.read(lastKnownLocationProvider), isNull);

        final sub = container.listen(liveLocationProvider, (_, _) {});
        final firstReading = await container.read(liveLocationProvider.future);
        expect(firstReading, isNotNull);
        expect(firstReading!.latitude, closeTo(-6.91474, 1e-6));
        expect(firstReading.longitude, closeTo(107.60981, 1e-6));

        // Wait until liveLocationProvider subscribes to watchReadings, then emit stream update.
        await adapter.streamReady.future;
        adapter.emitStreamPosition();
        await Future<void>.delayed(Duration.zero);

        final cachedBeforeDispose = container.read(lastKnownLocationProvider);
        expect(cachedBeforeDispose, isNotNull);
        expect(cachedBeforeDispose!.latitude, closeTo(-6.91512, 1e-6));
        expect(cachedBeforeDispose.longitude, closeTo(107.61045, 1e-6));

        // Closing the only listener auto-disposes liveLocationProvider.
        sub.close();
        await container.pump();
        expect(container.read(liveLocationProvider.exists), isFalse);
        await adapter.streamCancelled.future.timeout(
          const Duration(seconds: 2),
        );
        expect(adapter.streamCancelCount, 1);

        // Non-autoDispose lastKnownLocationProvider must still retain the accurate fix.
        final cachedAfterDispose = container.read(lastKnownLocationProvider);
        expect(cachedAfterDispose, isNotNull);
        expect(cachedAfterDispose!.latitude, closeTo(-6.91512, 1e-6));
        expect(cachedAfterDispose.longitude, closeTo(107.61045, 1e-6));
        expect(service.lastKnownReading?.latitude, closeTo(-6.91512, 1e-6));
        expect(service.lastKnownReading?.longitude, closeTo(107.61045, 1e-6));
      },
    );
  });
}

Position _makePosition({
  required double latitude,
  required double longitude,
  double accuracy = 8.0,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: DateTime.utc(2026, 4, 21, 15, 0),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
  isMocked: false,
);

class _FakeLocationAdapter implements LocationAdapter {
  _FakeLocationAdapter({
    required this.initialPosition,
    required this.streamPosition,
  });

  final Position initialPosition;
  final Position streamPosition;
  final Completer<void> streamReady = Completer<void>();
  final Completer<void> streamCancelled = Completer<void>();
  StreamController<Position>? _controller;
  int streamCancelCount = 0;

  void emitStreamPosition() {
    if (_controller != null && !_controller!.isClosed) {
      _controller!.add(streamPosition);
    }
  }

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async =>
      initialPosition;

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Stream<Position> getPositionStream(LocationSettings settings) {
    _controller = StreamController<Position>(
      onListen: () {
        if (!streamReady.isCompleted) {
          streamReady.complete();
        }
      },
      onCancel: () {
        streamCancelCount += 1;
        if (!streamCancelled.isCompleted) {
          streamCancelled.complete();
        }
      },
    );
    return _controller!.stream;
  }
}
