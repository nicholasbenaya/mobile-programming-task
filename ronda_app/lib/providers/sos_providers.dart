import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/data/remote/supabase_client_provider.dart';
import 'package:ronda_app/data/repositories/supabase_sos_repository.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/data/services/push_notification_service.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/sos_event.dart';
import 'package:ronda_app/domain/repositories/sos_repository.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Safe fallback repository when Supabase runtime config is absent (headless widget tests).
class UnconfiguredSosRepository implements SosRepository {
  const UnconfiguredSosRepository();

  static const ConfigurationFailure _notConfiguredFailure =
      ConfigurationFailure(
        message: 'Layanan darurat SOS belum terhubung ke server Supabase.',
        code: 'SOS_BACKEND_NOT_WIRED',
      );

  @override
  Future<SosEvent> triggerSos({
    required String siteId,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    required double latitude,
    required double longitude,
    String addressNote = '',
    String note = '',
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<SosEvent> triggerNearbySos({
    required double latitude,
    required double longitude,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    String addressNote = '',
    String note = '',
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<SosEvent> broadcastSosToResidents({
    required String sosId,
    int radiusMeters = 200,
  }) => Future.error(_notConfiguredFailure);

  @override
  Stream<List<SosEvent>> watchActiveSos(String siteId) =>
      Stream.value(const <SosEvent>[]);

  @override
  Stream<List<SosEvent>> watchSosHistory(String siteId, {int limit = 50}) =>
      Stream.value(const <SosEvent>[]);

  @override
  Future<SosEvent> acknowledgeSos(String sosId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<SosEvent> markOnScene(String sosId) =>
      Future.error(_notConfiguredFailure);

  @override
  Future<SosEvent> resolveSos({
    required String sosId,
    required String resolutionNote,
    String? localPhotoPath,
    Uint8List? resolutionPhotoBytes,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<SosEvent> cancelFalseAlarm({
    required String sosId,
    required String cancelReason,
  }) => Future.error(_notConfiguredFailure);

  @override
  Future<void> registerDeviceFcmToken({
    required String fcmToken,
    required DevicePlatform platform,
  }) async {}

  @override
  Future<void> removeDeviceFcmToken(String fcmToken) async {}
}

final sosRepositoryProvider = Provider<SosRepository>((ref) {
  if (!Env.isSupabaseConfigured) {
    return const UnconfiguredSosRepository();
  }
  try {
    return SupabaseSosRepository(client: ref.watch(supabaseClientProvider));
  } on ConfigurationFailure {
    return const UnconfiguredSosRepository();
  }
});

final pushNotificationServiceProvider = Provider<PushNotificationService>((
  ref,
) {
  final service = PushNotificationService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

typedef SosSnapshotState = ({
  SosStatus status,
  bool isEscalated,
  DateTime? broadcastAt,
});

/// Keeps Realtime SOS notification snapshot and deduplication state across
/// provider invalidations and route swaps, resetting only when site or user changes.
class SosNotificationSessionStore {
  String? _siteId;
  String? _userId;
  bool activeSeeded = false;
  bool historySeeded = false;
  final Map<String, SosSnapshotState> snapshot = <String, SosSnapshotState>{};
  final Set<String> deliveredTransitions = <String>{};

  void ensureScope({required String siteId, required String userId}) {
    if (_siteId == siteId && _userId == userId) {
      return;
    }
    _siteId = siteId;
    _userId = userId;
    activeSeeded = false;
    historySeeded = false;
    snapshot.clear();
    deliveredTransitions.clear();
  }
}

final sosNotificationSessionStoreProvider =
    Provider<SosNotificationSessionStore>(
      (ref) => SosNotificationSessionStore(),
    );

final activeSosEventsProvider = StreamProvider.family<List<SosEvent>, String>(
  (ref, siteId) => ref.watch(sosRepositoryProvider).watchActiveSos(siteId),
);

final sosHistoryProvider = StreamProvider.family<List<SosEvent>, String>(
  (ref, siteId) => ref.watch(sosRepositoryProvider).watchSosHistory(siteId),
);

/// Resolves and caches a temporary signed URL for a private SOS evidence photo.
final sosEvidenceSignedUrlProvider = FutureProvider.family<String, String>((
  ref,
  storagePath,
) async {
  ref.keepAlive();
  return ref
      .watch(sosRepositoryProvider)
      .createEvidenceSignedUrl(storagePath);
});

typedef SosLookupKey = ({String siteId, String sosId});

/// Resolves a single live [SosEvent] by ID from active SOS events or recent site history.
final sosEventByIdProvider = Provider.family<AsyncValue<SosEvent?>, SosLookupKey>(
  (ref, key) {
    final activeAsync = ref.watch(activeSosEventsProvider(key.siteId));
    final historyAsync = ref.watch(sosHistoryProvider(key.siteId));

    final activeList = activeAsync.asData?.value;
    if (activeList != null) {
      for (final item in activeList) {
        if (item.id == key.sosId) {
          return AsyncData(item);
        }
      }
    }

    final historyList = historyAsync.asData?.value;
    if (historyList != null) {
      for (final item in historyList) {
        if (item.id == key.sosId) {
          return AsyncData(item);
        }
      }
    }

    if (activeAsync.isLoading || historyAsync.isLoading) {
      return const AsyncLoading();
    }
    if (activeAsync.hasError) {
      return AsyncError(activeAsync.error!, activeAsync.stackTrace!);
    }
    if (historyAsync.hasError) {
      return AsyncError(historyAsync.error!, historyAsync.stackTrace!);
    }
    return const AsyncData(null);
  },
);

class SosActionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<T> _run<T>(String siteId, Future<T> Function() action) async {
    state = const AsyncLoading();
    try {
      final result = await action();
      ref.invalidate(activeSosEventsProvider(siteId));
      ref.invalidate(sosHistoryProvider(siteId));
      state = const AsyncData(null);
      return result;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<SosEvent> triggerSos({
    required String siteId,
    required SosCategory category,
    SosTier tier = SosTier.regu,
    required double latitude,
    required double longitude,
    String addressNote = '',
    String note = '',
  }) => _run(
    siteId,
    () => ref
        .read(sosRepositoryProvider)
        .triggerSos(
          siteId: siteId,
          category: category,
          tier: tier,
          latitude: latitude,
          longitude: longitude,
          addressNote: addressNote,
          note: note,
        ),
  );

  Future<SosEvent> triggerNearbySos({
    required double latitude,
    required double longitude,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    String addressNote = '',
    String note = '',
  }) async {
    state = const AsyncLoading();
    try {
      final result = await ref
          .read(sosRepositoryProvider)
          .triggerNearbySos(
            latitude: latitude,
            longitude: longitude,
            category: category,
            tier: tier,
            addressNote: addressNote,
            note: note,
          );
      state = const AsyncData(null);
      return result;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<SosEvent> broadcastSosToResidents({
    required String siteId,
    required String sosId,
    int radiusMeters = 200,
  }) => _run(
    siteId,
    () => ref
        .read(sosRepositoryProvider)
        .broadcastSosToResidents(sosId: sosId, radiusMeters: radiusMeters),
  );

  Future<SosEvent> acknowledgeSos({
    required String siteId,
    required String sosId,
  }) => _run(siteId, () => ref.read(sosRepositoryProvider).acknowledgeSos(sosId));

  Future<SosEvent> markOnScene({
    required String siteId,
    required String sosId,
  }) => _run(siteId, () => ref.read(sosRepositoryProvider).markOnScene(sosId));

  Future<SosEvent> resolveSos({
    required String siteId,
    required String sosId,
    required String resolutionNote,
    String? localPhotoPath,
    Uint8List? resolutionPhotoBytes,
  }) => _run(
    siteId,
    () => ref
        .read(sosRepositoryProvider)
        .resolveSos(
          sosId: sosId,
          resolutionNote: resolutionNote,
          localPhotoPath: localPhotoPath,
          resolutionPhotoBytes: resolutionPhotoBytes,
        ),
  );

  Future<SosEvent> cancelFalseAlarm({
    required String siteId,
    required String sosId,
    required String cancelReason,
  }) => _run(
    siteId,
    () => ref
        .read(sosRepositoryProvider)
        .cancelFalseAlarm(sosId: sosId, cancelReason: cancelReason),
  );
}

final sosActionControllerProvider =
    NotifierProvider<SosActionController, AsyncValue<void>>(
      SosActionController.new,
    );

/// Resolves accurate coordinates for an emergency SOS trigger using fresh live/cached GPS,
/// an active high-accuracy GPS fix, session/OS last-known readings, or the site fallback.
Future<ResolvedSosLocation> resolveReliableSosCoordinates(
  WidgetRef ref, {
  required double fallbackLatitude,
  required double fallbackLongitude,
}) async {
  // Only read liveLocationProvider when already active so SOS never spawns a duplicate
  // unwatched autoDispose GPS stream on screens like SharedTimelineHomeScreen.
  final live = ref.read(liveLocationProvider.exists)
      ? ref.read(liveLocationProvider).asData?.value
      : null;
  final cached = ref.read(lastKnownLocationProvider);
  final service = ref.read(locationServiceProvider);
  final lastKnownNotifier = ref.read(lastKnownLocationProvider.notifier);
  final resolved = await service.resolveReliableSosCoordinates(
    candidateReading: live ?? cached,
    fallbackLatitude: fallbackLatitude,
    fallbackLongitude: fallbackLongitude,
  );
  if (resolved.reading != null) {
    try {
      lastKnownNotifier.update(resolved.reading);
    } catch (_) {
      // Safe no-op if ProviderScope disposed while awaiting GPS.
    }
  }
  return resolved;
}

extension SosCategoryMeta on SosCategory {
  String get labelId => switch (this) {
    SosCategory.darurat => 'Darurat Umum',
    SosCategory.pencurian => 'Pencurian',
    SosCategory.kebakaran => 'Kebakaran',
    SosCategory.medis => 'Darurat Medis',
    SosCategory.orangMencurigakan => 'Orang Mencurigakan',
  };

  IconData get icon => switch (this) {
    SosCategory.darurat => Icons.emergency_outlined,
    SosCategory.pencurian => Icons.security_outlined,
    SosCategory.kebakaran => Icons.local_fire_department_outlined,
    SosCategory.medis => Icons.medical_services_outlined,
    SosCategory.orangMencurigakan => Icons.person_search_outlined,
  };
}

extension SosTierMeta on SosTier {
  String get labelId => switch (this) {
    SosTier.regu => '1. Darurat Petugas Jaga',
    SosTier.massal => '2. Darurat Massal Radius 200 m',
  };

  String get shortLabel => switch (this) {
    SosTier.regu => 'Darurat Petugas Jaga',
    SosTier.massal => 'Darurat Massal 200 m',
  };

  String get subtitleId => switch (this) {
    SosTier.regu => 'Alarm berbunyi di perangkat petugas jaga dan pengurus wilayah.',
    SosTier.massal =>
      'Untuk kebakaran atau bahaya kritis, siarkan juga ke warga dalam radius 200 m.',
  };

  IconData get icon => switch (this) {
    SosTier.regu => Icons.shield_outlined,
    SosTier.massal => Icons.campaign_outlined,
  };
}

extension SosStatusMeta on SosStatus {
  String get labelId => switch (this) {
    SosStatus.open => 'Menunggu Respons',
    SosStatus.acknowledged => 'Menuju Lokasi',
    SosStatus.onScene => 'Di Lokasi',
    SosStatus.resolved => 'Selesai',
    SosStatus.cancelledFalseAlarm => 'Dibatalkan Pelapor',
  };

  IconData get icon => switch (this) {
    SosStatus.open => Icons.warning_amber_rounded,
    SosStatus.acknowledged => Icons.directions_run_rounded,
    SosStatus.onScene => Icons.location_on_outlined,
    SosStatus.resolved => Icons.check_circle_outline,
    SosStatus.cancelledFalseAlarm => Icons.cancel_outlined,
  };

  StatusTone get tone => switch (this) {
    SosStatus.open => StatusTone.rejected,
    SosStatus.acknowledged => StatusTone.flagged,
    SosStatus.onScene => StatusTone.flagged,
    SosStatus.resolved => StatusTone.verified,
    SosStatus.cancelledFalseAlarm => StatusTone.offline,
  };
}
