import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/supabase_checkpoint_repository.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/repositories/checkpoint_repository.dart';
import 'package:ronda_app/presentation/map/qr_poster_exporter.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Non-color-only checkpoint status categories matching PRD FR-MAP-01.
enum CheckpointVisualStatus {
  verified,
  activeWindow,
  missed,
  upcoming,
  inactive,
}

extension CheckpointVisualStatusMeta on CheckpointVisualStatus {
  String get labelId => switch (this) {
    CheckpointVisualStatus.verified => 'Selesai',
    CheckpointVisualStatus.activeWindow => 'Waktunya Scan',
    CheckpointVisualStatus.missed => 'Terlewat',
    CheckpointVisualStatus.upcoming => 'Mendatang',
    CheckpointVisualStatus.inactive => 'Nonaktif',
  };

  IconData get icon => switch (this) {
    CheckpointVisualStatus.verified => Icons.check_circle_outline,
    CheckpointVisualStatus.activeWindow => Icons.qr_code_scanner_rounded,
    CheckpointVisualStatus.missed => Icons.warning_amber_rounded,
    CheckpointVisualStatus.upcoming => Icons.schedule_outlined,
    CheckpointVisualStatus.inactive => Icons.block_rounded,
  };

  StatusTone get badgeTone => switch (this) {
    CheckpointVisualStatus.verified => StatusTone.verified,
    CheckpointVisualStatus.activeWindow => StatusTone.flagged,
    CheckpointVisualStatus.missed => StatusTone.rejected,
    CheckpointVisualStatus.upcoming => StatusTone.offline,
    CheckpointVisualStatus.inactive => StatusTone.offline,
  };
}

/// Pure resolver computing a checkpoint's operational status for the current patrol window.
CheckpointVisualStatus resolveCheckpointVisualStatus({
  required Checkpoint checkpoint,
  CheckpointPatrolSummary? summary,
  bool isVerifiedInCurrentRound = false,
  DateTime? now,
}) {
  if (!checkpoint.isActive) {
    return CheckpointVisualStatus.inactive;
  }
  if (isVerifiedInCurrentRound || (summary != null && summary.verifiedCount > 0)) {
    return CheckpointVisualStatus.verified;
  }

  final rawTarget = checkpoint.targetTimeLocal?.trim();
  if (rawTarget == null || rawTarget.isEmpty) {
    return CheckpointVisualStatus.activeWindow;
  }

  final parts = rawTarget.split(':');
  if (parts.length != 2) {
    return CheckpointVisualStatus.upcoming;
  }
  final targetHour = int.tryParse(parts[0]);
  final targetMinute = int.tryParse(parts[1]);
  if (targetHour == null || targetMinute == null) {
    return CheckpointVisualStatus.upcoming;
  }

  final current = now ?? DateTime.now();
  final targetMinutes = targetHour * 60 + targetMinute;
  final currentMinutes = current.hour * 60 + current.minute;
  final diff = currentMinutes - targetMinutes;

  if (diff >= -30 && diff <= 30) {
    return CheckpointVisualStatus.activeWindow;
  }
  if (diff > 30) {
    return CheckpointVisualStatus.missed;
  }
  return CheckpointVisualStatus.upcoming;
}

/// Returns human-friendly collective round status label for V3 map pins and list cards.
String collectiveCheckpointStatusLabel(
  CheckpointVisualStatus status, {
  required SiteRole role,
  required bool verifiedInCurrentRound,
  bool verifiedByCurrentUser = false,
}) {
  if (status == CheckpointVisualStatus.verified &&
      verifiedInCurrentRound &&
      role == SiteRole.officer) {
    return verifiedByCurrentUser ? 'Selesai' : 'Selesai oleh rekan';
  }
  if (status == CheckpointVisualStatus.activeWindow) {
    return 'Aktif';
  }
  return status.labelId;
}

/// Safe fallback repository when Supabase runtime config is absent (e.g., offline widget tests).
class UnconfiguredCheckpointRepository implements CheckpointRepository {
  const UnconfiguredCheckpointRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message: 'Layanan pos patroli belum terhubung ke server Supabase.',
        code: 'CHECKPOINT_BACKEND_NOT_WIRED',
      );

  @override
  Stream<List<Checkpoint>> watchCheckpoints(
    String siteId, {
    bool activeOnly = false,
  }) => Stream.value(const <Checkpoint>[]);

  @override
  Future<Checkpoint> createCheckpoint({
    required String siteId,
    required String code,
    required String name,
    String description = '',
    required double latitude,
    required double longitude,
    int radiusMeters = 30,
    int sortOrder = 0,
    String? targetTimeLocal,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<Checkpoint> updateCheckpoint({
    required String checkpointId,
    String? code,
    String? name,
    String? description,
    double? latitude,
    double? longitude,
    int? radiusMeters,
    int? sortOrder,
    String? targetTimeLocal,
    bool clearTargetTimeLocal = false,
    bool? isActive,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> deactivateCheckpoint(String checkpointId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<CheckpointQrPayload> getAdminQrPayload(String checkpointId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<CheckpointQrPayload> regenerateQrToken(String checkpointId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<List<CheckpointPatrolSummary>> fetchPatrolSummary({
    required String siteId,
    DateTime? since,
  }) async => const <CheckpointPatrolSummary>[];
}

final checkpointRepositoryProvider = Provider<CheckpointRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredCheckpointRepository();
  }
  try {
    return SupabaseCheckpointRepository(ref.watch(supabaseClientProvider));
  } on ConfigurationFailure {
    return const UnconfiguredCheckpointRepository();
  }
});

class _HeadlessTestLocationAdapter implements LocationAdapter {
  const _HeadlessTestLocationAdapter();

  static final MissingPluginException _missingPlugin = MissingPluginException(
    'No geolocator plugin in FLUTTER_TEST.',
  );

  @override
  Future<bool> isLocationServiceEnabled() => Future<bool>.error(_missingPlugin);

  @override
  Future<LocationPermission> checkPermission() =>
      Future<LocationPermission>.error(_missingPlugin);

  @override
  Future<LocationPermission> requestPermission() =>
      Future<LocationPermission>.error(_missingPlugin);

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) =>
      Future<Position>.error(_missingPlugin);

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      Stream<Position>.error(_missingPlugin);
}

final locationServiceProvider = Provider<LocationService>((ref) {
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
    return LocationService(adapter: const _HeadlessTestLocationAdapter());
  }
  return LocationService();
});

final qrPosterExporterProvider = Provider<QrPosterExporter>(
  (ref) => const SharePlusQrPosterExporter(),
);

typedef CheckpointWatchQuery = ({String siteId, bool activeOnly});

final siteCheckpointsProvider =
    StreamProvider.family<List<Checkpoint>, CheckpointWatchQuery>((ref, query) {
      return ref
          .watch(checkpointRepositoryProvider)
          .watchCheckpoints(query.siteId, activeOnly: query.activeOnly);
    });

final sitePatrolSummaryProvider =
    FutureProvider.family<Map<String, CheckpointPatrolSummary>, String>((
      ref,
      siteId,
    ) async {
      final since = DateTime.now().toUtc().subtract(const Duration(hours: 24));
      final items = await ref
          .watch(checkpointRepositoryProvider)
          .fetchPatrolSummary(siteId: siteId, since: since);
      return <String, CheckpointPatrolSummary>{
        for (final item in items) item.checkpointId: item,
      };
    });

/// Streams recent site check-ins (Staff only) for live collective round status on the V3 map.
final mapShiftCheckinsProvider =
    StreamProvider.family<List<PatrolCheckin>, String>((ref, siteId) {
      final since = DateTime.now().toUtc().subtract(const Duration(hours: 12));
      return ref
          .watch(checkinRepositoryProvider)
          .watchShiftCheckins(siteId: siteId, since: since);
    });

/// Session-scoped last known GPS fix preserved across tab switches even after
/// [liveLocationProvider] auto-disposes when leaving the map screen.
class LastKnownLocationNotifier extends Notifier<LocationReading?> {
  @override
  LocationReading? build() {
    return ref.watch(locationServiceProvider).lastKnownReading;
  }

  void update(LocationReading? reading) {
    if (reading == null) {
      return;
    }
    final service = ref.read(locationServiceProvider);
    service.recordReading(reading);
    state = service.lastKnownReading ?? reading;
  }
}

final lastKnownLocationProvider =
    NotifierProvider<LastKnownLocationNotifier, LocationReading?>(
      LastKnownLocationNotifier.new,
    );

/// Streams live GPS location while gracefully handling missing platform plugins or denied GPS.
final liveLocationProvider = StreamProvider.autoDispose<LocationReading?>(
  (ref) async* {
    final service = ref.watch(locationServiceProvider);
    final lastKnownNotifier = ref.read(lastKnownLocationProvider.notifier);
    var disposed = false;
    ref.onDispose(() {
      disposed = true;
    });
    try {
      final initial = await service.getCurrentReading(
        timeout: const Duration(seconds: 8),
      );
      if (!disposed) {
        lastKnownNotifier.update(initial);
      } else {
        service.recordReading(initial);
      }
      yield initial;
      yield* service.watchReadings(distanceFilterMeters: 5).map((reading) {
        if (!disposed) {
          lastKnownNotifier.update(reading);
        } else {
          service.recordReading(reading);
        }
        return reading;
      });
    } on MissingPluginException {
      yield null;
    } on AppFailure catch (failure) {
      if (failure.cause is MissingPluginException) {
        yield null;
        return;
      }
      rethrow;
    } catch (error, stackTrace) {
      throw AppFailure.fromException(error, stackTrace);
    }
  },
  // Explicit tap-to-retry lives on the GPS status pill; avoid background retry timers.
  retry: (retryCount, error) => null,
);

class CheckpointActionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<Checkpoint> createCheckpoint({
    required String siteId,
    required String code,
    required String name,
    String description = '',
    required double latitude,
    required double longitude,
    int radiusMeters = 30,
    int sortOrder = 0,
    String? targetTimeLocal,
  }) async {
    state = const AsyncLoading();
    try {
      final created = await ref
          .read(checkpointRepositoryProvider)
          .createCheckpoint(
            siteId: siteId,
            code: code,
            name: name,
            description: description,
            latitude: latitude,
            longitude: longitude,
            radiusMeters: radiusMeters,
            sortOrder: sortOrder,
            targetTimeLocal: targetTimeLocal,
          );
      state = const AsyncData(null);
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<Checkpoint> updateCheckpoint({
    required String checkpointId,
    String? code,
    String? name,
    String? description,
    double? latitude,
    double? longitude,
    int? radiusMeters,
    int? sortOrder,
    String? targetTimeLocal,
    bool clearTargetTimeLocal = false,
    bool? isActive,
  }) async {
    state = const AsyncLoading();
    try {
      final updated = await ref
          .read(checkpointRepositoryProvider)
          .updateCheckpoint(
            checkpointId: checkpointId,
            code: code,
            name: name,
            description: description,
            latitude: latitude,
            longitude: longitude,
            radiusMeters: radiusMeters,
            sortOrder: sortOrder,
            targetTimeLocal: targetTimeLocal,
            clearTargetTimeLocal: clearTargetTimeLocal,
            isActive: isActive,
          );
      state = const AsyncData(null);
      return updated;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> deactivateCheckpoint(String checkpointId) async {
    state = const AsyncLoading();
    try {
      await ref
          .read(checkpointRepositoryProvider)
          .deactivateCheckpoint(checkpointId);
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<CheckpointQrPayload> getAdminQrPayload(String checkpointId) {
    return ref
        .read(checkpointRepositoryProvider)
        .getAdminQrPayload(checkpointId);
  }

  Future<CheckpointQrPayload> regenerateQrToken(String checkpointId) {
    return ref
        .read(checkpointRepositoryProvider)
        .regenerateQrToken(checkpointId);
  }
}

final checkpointActionControllerProvider =
    NotifierProvider<CheckpointActionController, AsyncValue<void>>(
      CheckpointActionController.new,
    );
