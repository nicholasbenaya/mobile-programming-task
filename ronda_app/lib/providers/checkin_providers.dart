import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/local/offline_database.dart';
import 'package:ronda_app/data/local/offline_queue_dao.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/offline_checkin_repository.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/sync_worker.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/repositories/checkin_repository.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Safe fallback check-in repository when Supabase env is absent (offline widget tests).
class UnconfiguredCheckinRepository implements CheckinRepository {
  const UnconfiguredCheckinRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message: 'Layanan check-in belum terhubung ke server Supabase.',
        code: 'CHECKIN_BACKEND_NOT_WIRED',
      );

  @override
  Future<CheckinSubmitOutcome> submitCheckin(CheckinSubmissionDraft draft) =>
      Future.error(_notConfiguredFailure);

  @override
  Stream<List<PatrolCheckin>> watchShiftCheckins({
    required String siteId,
    DateTime? since,
    String? officerId,
  }) => Stream.value(const <PatrolCheckin>[]);

  @override
  Stream<int> watchPendingOfflineCount(String siteId) => Stream.value(0);

  @override
  Future<List<OfflineQueueItem>> fetchPendingOfflineItems(String siteId) async =>
      const <OfflineQueueItem>[];

  @override
  Future<SyncRunSummary> syncNow() async => const SyncRunSummary(
    syncedCount: 0,
    failedCount: 0,
    remainingCount: 0,
  );

  @override
  Future<List<PatrolCheckin>> fetchAuditQueue({
    required String siteId,
    AuditQueueFilter filter = const AuditQueueFilter(),
  }) async => const <PatrolCheckin>[];

  @override
  Future<String> getEvidenceSignedUrl(
    String storagePath, {
    Duration expiresIn = const Duration(minutes: 15),
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<PatrolCheckin> reviewCheckinManual({
    required String checkinId,
    required ManualReviewStatus decision,
    required String reviewNote,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<List<CheckinAuditLog>> fetchCheckinAuditLogs(String checkinId) async =>
      const <CheckinAuditLog>[];

  @override
  Future<List<PatrolCheckin>> fetchEmptyHouseCheckins(
    String emptyHouseWatchId,
  ) async => const <PatrolCheckin>[];
}

final forensicPhotoServiceProvider = Provider<ForensicPhotoService>(
  (ref) => ForensicPhotoService(),
);

final connectivityMonitorProvider = Provider<ConnectivityMonitor>(
  (ref) => ConnectivityPlusMonitor(),
);

/// Streams live online/offline status while safely defaulting to online in headless tests.
final isOnlineProvider = StreamProvider.autoDispose<bool>(
  (ref) async* {
    final monitor = ref.watch(connectivityMonitorProvider);
    try {
      yield await monitor.isOnline();
      yield* monitor.watchOnlineChanges();
    } on MissingPluginException {
      yield true;
    } catch (_) {
      yield true;
    }
  },
  retry: (retryCount, error) => null,
);

/// Offline-first [CheckinRepository] backed by SQLite + Supabase RPC/Storage.
final checkinRepositoryProvider = Provider<CheckinRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredCheckinRepository();
  }
  try {
    final client = ref.watch(supabaseClientProvider);
    final db = OfflineDatabase();
    final dao = SqfliteOfflineQueueDao(db);
    final monitor = ref.watch(connectivityMonitorProvider);
    final syncWorker = SyncWorker(
      queueStore: dao,
      uploader: SupabaseCheckinRemoteUploader(client),
      connectivityMonitor: monitor,
    );
    syncWorker.start();
    ref.onDispose(() async {
      await syncWorker.dispose();
      await dao.dispose();
      await db.close();
    });

    return OfflineCheckinRepository(
      client: client,
      queueStore: dao,
      syncWorker: syncWorker,
      connectivityMonitor: monitor,
    );
  } on ConfigurationFailure {
    return const UnconfiguredCheckinRepository();
  }
});

final pendingOfflineCountProvider = StreamProvider.family<int, String>(
  (ref, siteId) =>
      ref.watch(checkinRepositoryProvider).watchPendingOfflineCount(siteId),
);

final pendingOfflineItemsProvider =
    FutureProvider.family<List<OfflineQueueItem>, String>(
      (ref, siteId) =>
          ref.watch(checkinRepositoryProvider).fetchPendingOfflineItems(siteId),
    );

class CheckinActionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<CheckinSubmitOutcome> submitCheckin(
    CheckinSubmissionDraft draft,
  ) async {
    state = const AsyncLoading();
    try {
      final outcome = await ref
          .read(checkinRepositoryProvider)
          .submitCheckin(draft);
      ref.invalidate(pendingOfflineItemsProvider(draft.siteId));
      ref.invalidate(sitePatrolSummaryProvider(draft.siteId));
      state = const AsyncData(null);
      return outcome;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<SyncRunSummary> syncNow(String siteId) async {
    state = const AsyncLoading();
    try {
      final summary = await ref.read(checkinRepositoryProvider).syncNow();
      ref.invalidate(pendingOfflineItemsProvider(siteId));
      ref.invalidate(sitePatrolSummaryProvider(siteId));
      state = const AsyncData(null);
      return summary;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}

final checkinActionControllerProvider =
    NotifierProvider<CheckinActionController, AsyncValue<void>>(
      CheckinActionController.new,
    );

/// Formats a UTC timestamp into crisp monospaced WIB (`UTC+7`) `HH:mm:ss WIB`.
String formatForensicWibTime(DateTime utcTime) {
  final wib = utcTime.toUtc().add(const Duration(hours: 7));
  final hh = wib.hour.toString().padLeft(2, '0');
  final mm = wib.minute.toString().padLeft(2, '0');
  final ss = wib.second.toString().padLeft(2, '0');
  return '$hh:$mm:$ss WIB';
}

/// Formats human-friendly WIB capture time + collective round assignment for offline queue items.
String formatOfflineRoundAssignment(
  DateTime capturedAtUtc, {
  PatrolRoundConfig config = const PatrolRoundConfig(),
}) {
  final wib = capturedAtUtc.toUtc().add(config.timezoneOffset);
  final hh = wib.hour.toString().padLeft(2, '0');
  final mm = wib.minute.toString().padLeft(2, '0');
  final window = PatrolRoundEngine.resolveWindowForTimestamp(
    timestamp: capturedAtUtc,
    config: config,
  );
  return 'Diambil pukul $hh:$mm WIB · Masuk ${window.shortLabel}';
}

extension CheckinFlagReasonLabels on CheckinFlagReason {
  String get labelId => switch (this) {
    CheckinFlagReason.qrInvalidOrRevoked =>
      'Kode QR tidak valid atau sudah dicabut',
    CheckinFlagReason.mockGpsDetected =>
      'Lokasi palsu (Fake GPS) terdeteksi',
    CheckinFlagReason.outsideGeofenceExtreme =>
      'Jarak terlalu jauh dari radius pos',
    CheckinFlagReason.outsideGeofenceBorderline =>
      'Sedikit di luar batas radius pos',
    CheckinFlagReason.lowGpsAccuracy =>
      'Akurasi sinyal GPS rendah (> 35 m)',
    CheckinFlagReason.outsideShiftWindow =>
      'Di luar jam jadwal shift aktif',
    CheckinFlagReason.offlineDelayOrClockSkew =>
      'Sinkronisasi tertunda atau jam perangkat meleset',
    CheckinFlagReason.photoHashMissingOrMismatch =>
      'Integritas hash foto tidak valid',
    CheckinFlagReason.qrBypassedDamaged =>
      'Stiker QR rusak, verifikasi lewat foto langsung',
    CheckinFlagReason.qrToPhotoDriftExceeded =>
      'Lokasi atau waktu foto terlalu jauh dari pindai QR',
    CheckinFlagReason.clockTamperDetected =>
      'Ketidaksesuaian jam perangkat terdeteksi',
    CheckinFlagReason.offlineRebootUnverifiedClock =>
      'Perangkat sempat mati saat antre offline, perlu tinjauan',
  };
}

extension OfflineSyncStateLabels on OfflineSyncState {
  String get labelId => switch (this) {
    OfflineSyncState.pending => 'Menunggu Sinkronisasi',
    OfflineSyncState.uploadingPhoto => 'Mengunggah Foto',
    OfflineSyncState.submitting => 'Mengirim Data',
    OfflineSyncState.synced => 'Tersinkronisasi',
    OfflineSyncState.failed => 'Gagal Sinkronisasi',
  };
}
