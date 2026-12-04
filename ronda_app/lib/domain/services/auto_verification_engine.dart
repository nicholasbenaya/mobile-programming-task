import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/domain/services/qr_codec.dart';

/// Input forensic snapshot for deterministic check-in integrity evaluation.
class AutoVerificationInput {
  const AutoVerificationInput({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.isMocked,
    required this.photoSha256,
    required this.capturedAtClient,
    required this.evaluatedAtServer,
    required this.isOfflineSubmission,
    this.checkpoint,
    this.emptyHouseWatch,
    this.qrRawPayload = '',
    this.qrSecret,
    this.isQrDamagedBypass = false,
    this.qrScannedLat,
    this.qrScannedLng,
    this.qrScannedAt,
    this.qrToPhotoDistanceMeters,
    this.qrToPhotoSeconds,
    this.monotonicDeltaMs,
    this.deviceRebooted = false,
    this.exifCapturedAt,
    this.exifLat,
    this.exifLng,
    this.photoPath,
    this.expectedPhotoPathPrefix,
    this.activeSchedule,
    this.officerId,
  }) : assert(
          checkpoint != null || emptyHouseWatch != null,
          'Either checkpoint or emptyHouseWatch must be provided.',
        );

  final Checkpoint? checkpoint;
  final EmptyHouseWatch? emptyHouseWatch;
  final String qrRawPayload;
  final String? qrSecret;
  final bool isQrDamagedBypass;
  final double? qrScannedLat;
  final double? qrScannedLng;
  final DateTime? qrScannedAt;
  final double? qrToPhotoDistanceMeters;
  final int? qrToPhotoSeconds;
  final int? monotonicDeltaMs;
  final bool deviceRebooted;
  final DateTime? exifCapturedAt;
  final double? exifLat;
  final double? exifLng;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool isMocked;
  final String photoSha256;
  final String? photoPath;
  final String? expectedPhotoPathPrefix;
  final DateTime capturedAtClient;
  final DateTime evaluatedAtServer;
  final bool isOfflineSubmission;
  final PatrolSchedule? activeSchedule;
  final String? officerId;
}

/// Deterministic output mirroring server-side `submit_patrol_checkin` rules.
class AutoVerificationResult {
  const AutoVerificationResult({
    required this.autoStatus,
    required this.flagReasons,
    required this.distanceMeters,
    required this.scannedTokenVersion,
    this.qrToPhotoDistanceMeters,
    this.qrToPhotoSeconds,
  });

  final AutoVerificationStatus autoStatus;
  final List<CheckinFlagReason> flagReasons;
  final double distanceMeters;
  final int scannedTokenVersion;
  final double? qrToPhotoDistanceMeters;
  final int? qrToPhotoSeconds;

  bool get isAutoVerified => autoStatus == AutoVerificationStatus.autoVerified;
  bool get isFlaggedForReview =>
      autoStatus == AutoVerificationStatus.flaggedReview;
  bool get isAutoRejected => autoStatus == AutoVerificationStatus.autoRejected;
}

/// Pure-Dart mirror of PostgreSQL `submit_patrol_checkin` integrity checks
/// used for immediate pre-submit and offline officer feedback.
abstract final class AutoVerificationEngine {
  static const double lowGpsAccuracyThresholdMeters = 35.0;
  static const double maxQrToPhotoDistanceMeters = 30.0;
  static const int maxQrToPhotoSeconds = 120;
  static const double emptyHouseRadiusMeters = 30.0;
  static const Duration maxOfflineSyncDelay = Duration(minutes: 30);
  static const Duration maxClockSkew = Duration(minutes: 5);
  static const Duration _wibOffset = Duration(hours: 7);
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-fA-F]{64}$');

  static AutoVerificationResult evaluate(AutoVerificationInput input) {
    final reasons = <CheckinFlagReason>[];
    var hasHardFail = false;
    var hasSoftFlag = false;

    void addReason(CheckinFlagReason reason) {
      if (reasons.contains(reason)) {
        return;
      }
      reasons.add(reason);
      if (reason.isHardFail) {
        hasHardFail = true;
      } else {
        hasSoftFlag = true;
      }
    }

    final capturedUtc = input.capturedAtClient.toUtc();
    final serverUtc = input.evaluatedAtServer.toUtc();
    var scannedVersion = 0;
    double distanceMeters;
    double? computedQrDistance = input.qrToPhotoDistanceMeters;
    int? computedQrSeconds = input.qrToPhotoSeconds;

    if (input.emptyHouseWatch != null) {
      final watch = input.emptyHouseWatch!;
      distanceMeters = HaversineCalculator.distanceMeters(
        lat1: input.latitude,
        lng1: input.longitude,
        lat2: watch.latitude,
        lng2: watch.longitude,
      );

      final wibDate = capturedUtc.add(_wibOffset);
      final isActiveWatch =
          watch.isActiveOnDate(wibDate) || watch.isActiveOnDate(capturedUtc);
      if (!isActiveWatch || distanceMeters > emptyHouseRadiusMeters) {
        addReason(CheckinFlagReason.outsideGeofenceExtreme);
      }
    } else {
      final checkpoint = input.checkpoint!;
      distanceMeters = HaversineCalculator.distanceMeters(
        lat1: input.latitude,
        lng1: input.longitude,
        lat2: checkpoint.latitude,
        lng2: checkpoint.longitude,
      );
      final extremeLimitMeters = HaversineCalculator.extremeGeofenceLimitMeters(
        checkpoint.radiusMeters,
      );

      if (distanceMeters > extremeLimitMeters) {
        addReason(CheckinFlagReason.outsideGeofenceExtreme);
      } else if (distanceMeters > checkpoint.radiusMeters) {
        addReason(CheckinFlagReason.outsideGeofenceBorderline);
      }

      if (input.isQrDamagedBypass) {
        // Damaged QR fallback requires the officer to be inside the active checkpoint radius.
        if (checkpoint.isActive && distanceMeters <= checkpoint.radiusMeters) {
          addReason(CheckinFlagReason.qrBypassedDamaged);
        } else {
          addReason(CheckinFlagReason.qrInvalidOrRevoked);
        }
      } else {
        final parsedQr = QrCodec.tryParse(input.qrRawPayload);
        scannedVersion = parsedQr?.tokenVersion ??
            QrCodec.extractVersionOrZero(input.qrRawPayload);

        var qrValid = parsedQr != null &&
            QrCodec.matchesCheckpoint(qr: parsedQr, checkpoint: checkpoint);
        if (qrValid && input.qrSecret != null) {
          qrValid = QrCodec.verifySignature(
            qr: parsedQr,
            secret: input.qrSecret!,
          );
        }
        if (!qrValid) {
          addReason(CheckinFlagReason.qrInvalidOrRevoked);
        }

        if (input.qrScannedLat != null && input.qrScannedLng != null) {
          computedQrDistance = HaversineCalculator.distanceMeters(
            lat1: input.qrScannedLat!,
            lng1: input.qrScannedLng!,
            lat2: input.latitude,
            lng2: input.longitude,
          );
        }
        if (input.qrScannedAt != null) {
          computedQrSeconds =
              capturedUtc.difference(input.qrScannedAt!.toUtc()).inSeconds.abs();
        }

        final photoBeforeQr = input.qrScannedAt != null &&
            capturedUtc.isBefore(
              input.qrScannedAt!.toUtc().subtract(const Duration(seconds: 5)),
            );
        if (photoBeforeQr ||
            (computedQrDistance != null &&
                computedQrDistance > maxQrToPhotoDistanceMeters) ||
            (computedQrSeconds != null &&
                computedQrSeconds > maxQrToPhotoSeconds)) {
          addReason(CheckinFlagReason.qrToPhotoDriftExceeded);
        }
      }
    }

    if (input.isMocked) {
      addReason(CheckinFlagReason.mockGpsDetected);
    }

    final normalizedHash = input.photoSha256.trim();
    var photoValid = _sha256Pattern.hasMatch(normalizedHash);
    if (photoValid && input.photoPath != null) {
      final path = input.photoPath!.trim();
      if (path.isEmpty) {
        photoValid = false;
      } else if (input.expectedPhotoPathPrefix != null &&
          !path.startsWith(input.expectedPhotoPathPrefix!)) {
        photoValid = false;
      }
    }
    if (!photoValid) {
      addReason(CheckinFlagReason.photoHashMissingOrMismatch);
    }

    if (!input.accuracyMeters.isFinite ||
        input.accuracyMeters < 0 ||
        input.accuracyMeters > lowGpsAccuracyThresholdMeters) {
      addReason(CheckinFlagReason.lowGpsAccuracy);
    }

    // Authoritative clock validation via monotonic uptime delta or reboot fallback.
    if (input.deviceRebooted) {
      final syncLag = serverUtc.difference(capturedUtc);
      if (syncLag < -maxClockSkew) {
        addReason(CheckinFlagReason.clockTamperDetected);
      } else if (syncLag > maxOfflineSyncDelay) {
        addReason(CheckinFlagReason.offlineRebootUnverifiedClock);
      }
    } else if (input.monotonicDeltaMs != null) {
      if (input.monotonicDeltaMs! < 0) {
        addReason(CheckinFlagReason.clockTamperDetected);
      } else {
        final authoritativeCapturedAt = serverUtc.subtract(
          Duration(milliseconds: input.monotonicDeltaMs!),
        );
        final drift = authoritativeCapturedAt.difference(capturedUtc).abs();
        if (drift > maxClockSkew) {
          addReason(CheckinFlagReason.clockTamperDetected);
        }
      }
    } else {
      final skew = serverUtc.difference(capturedUtc);
      final maxAllowedLag =
          input.isOfflineSubmission ? maxOfflineSyncDelay : maxClockSkew;
      if (skew < -maxClockSkew || skew > maxAllowedLag) {
        addReason(CheckinFlagReason.offlineDelayOrClockSkew);
      }
    }

    final autoStatus = hasHardFail
        ? AutoVerificationStatus.autoRejected
        : hasSoftFlag
            ? AutoVerificationStatus.flaggedReview
            : AutoVerificationStatus.autoVerified;

    return AutoVerificationResult(
      autoStatus: autoStatus,
      flagReasons: List<CheckinFlagReason>.unmodifiable(reasons),
      distanceMeters: distanceMeters,
      scannedTokenVersion: scannedVersion,
      qrToPhotoDistanceMeters: computedQrDistance,
      qrToPhotoSeconds: computedQrSeconds,
    );
  }
}
