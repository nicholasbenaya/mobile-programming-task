import 'dart:typed_data';

import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/sos_event.dart';

/// Contract for emergency SOS dispatch, live response lifecycle, and FCM device token registration.
abstract interface class SosRepository {
  Future<SosEvent> triggerSos({
    required String siteId,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    required double latitude,
    required double longitude,
    String addressNote = '',
    String note = '',
  });

  Future<SosEvent> triggerNearbySos({
    required double latitude,
    required double longitude,
    SosCategory category = SosCategory.darurat,
    SosTier tier = SosTier.regu,
    String addressNote = '',
    String note = '',
  });

  Future<SosEvent> broadcastSosToResidents({
    required String sosId,
    int radiusMeters = 200,
  });

  Stream<List<SosEvent>> watchActiveSos(String siteId);

  Stream<List<SosEvent>> watchSosHistory(
    String siteId, {
    int limit = 50,
  });

  Future<SosEvent> acknowledgeSos(String sosId);

  Future<SosEvent> markOnScene(String sosId);

  Future<SosEvent> resolveSos({
    required String sosId,
    required String resolutionNote,
    String? localPhotoPath,
    Uint8List? resolutionPhotoBytes,
  });

  Future<String> createEvidenceSignedUrl(
    String storagePath, {
    int expiresInSeconds = 3600,
  });

  Future<SosEvent> cancelFalseAlarm({
    required String sosId,
    required String cancelReason,
  });

  Future<void> registerDeviceFcmToken({
    required String fcmToken,
    required DevicePlatform platform,
  });

  Future<void> removeDeviceFcmToken(String fcmToken);
}
