import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:ronda_app/core/errors/app_failure.dart';

/// Immutable GPS reading including accuracy and mock-location anti-spoofing flag.
class LocationReading {
  const LocationReading({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.isMocked,
    required this.capturedAtUtc,
    required this.monotonicMs,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool isMocked;
  final DateTime capturedAtUtc;
  final int monotonicMs;
}

/// Source used when resolving coordinates for an emergency SOS report.
enum SosLocationSource {
  liveFresh,
  activeGpsFix,
  sessionLastKnown,
  osLastKnown,
  fallbackWithoutGps,
}

/// Resolved coordinates and provenance metadata for an emergency SOS report.
class ResolvedSosLocation {
  const ResolvedSosLocation({
    required this.latitude,
    required this.longitude,
    required this.source,
    this.reading,
  });

  final double latitude;
  final double longitude;
  final SosLocationSource source;
  final LocationReading? reading;

  bool get usedFallbackWithoutGps =>
      source == SosLocationSource.fallbackWithoutGps;
}

/// Platform adapter over `geolocator` so [LocationService] can be unit tested cleanly.
abstract interface class LocationAdapter {
  Future<bool> isLocationServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position> getCurrentPosition(LocationSettings settings);
  Future<Position?> getLastKnownPosition();
  Stream<Position> getPositionStream(LocationSettings settings);
}

class _GeolocatorAdapter implements LocationAdapter {
  const _GeolocatorAdapter();

  @override
  Future<bool> isLocationServiceEnabled() =>
      Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) =>
      Geolocator.getCurrentPosition(locationSettings: settings);

  @override
  Future<Position?> getLastKnownPosition() => Geolocator.getLastKnownPosition();

  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      Geolocator.getPositionStream(locationSettings: settings);
}

/// High-accuracy GPS service with permission handling and mock-location detection.
class LocationService {
  LocationService({
    LocationAdapter? adapter,
    DateTime Function()? clock,
    Stopwatch? monotonicClock,
  })  : _adapter = adapter ?? const _GeolocatorAdapter(),
        _clock = clock ?? _defaultUtcClock,
        _stopwatch = monotonicClock ?? (Stopwatch()..start());

  final LocationAdapter _adapter;
  final DateTime Function() _clock;
  final Stopwatch _stopwatch;
  LocationReading? _lastKnownReading;

  LocationReading? get lastKnownReading => _lastKnownReading;

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  static bool _hasValidLatLng(double latitude, double longitude) {
    return latitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude.isFinite &&
        longitude >= -180 &&
        longitude <= 180;
  }

  /// Stores [reading] in session memory when non-null and not older than the cached fix.
  void recordReading(LocationReading? reading) {
    if (reading == null || !_hasValidLatLng(reading.latitude, reading.longitude)) {
      return;
    }
    final existing = _lastKnownReading;
    if (existing == null ||
        !reading.capturedAtUtc.toUtc().isBefore(existing.capturedAtUtc.toUtc())) {
      _lastKnownReading = reading;
    }
  }

  /// Formats an SOS address note with an explicit GPS fallback notice when fallback coordinates were used.
  static String formatSosAddressNoteWithGpsStatus({
    required String baseAddressNote,
    required bool usedFallbackWithoutGps,
  }) {
    final trimmed = baseAddressNote.trim();
    if (!usedFallbackWithoutGps) {
      return trimmed;
    }
    if (trimmed.isEmpty) {
      return 'GPS pelapor tidak aktif (titik perkiraan pusat wilayah)';
    }
    return '$trimmed (GPS pelapor tidak aktif)';
  }

  Future<void> ensureLocationReady() async {
    final serviceEnabled = await _adapter.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const PermissionFailure(
        message:
            'Layanan lokasi GPS perangkat tidak aktif. Aktifkan GPS untuk melanjutkan patroli.',
        code: 'LOCATION_SERVICE_DISABLED',
      );
    }

    var permission = await _adapter.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await _adapter.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw const PermissionFailure(
        message:
            'Izin lokasi diperlukan untuk memverifikasi jarak check-in patroli.',
        code: 'LOCATION_PERMISSION_DENIED',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw const PermissionFailure(
        message:
            'Izin lokasi ditolak permanen. Buka Pengaturan aplikasi untuk mengaktifkan akses lokasi.',
        code: 'LOCATION_PERMISSION_DENIED_FOREVER',
      );
    }
  }

  /// Captures a single high-accuracy GPS reading with `isMocked` anti-spoofing flag.
  Future<LocationReading> getCurrentReading({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      await ensureLocationReady();
      final position = await _adapter.getCurrentPosition(
        LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeout,
        ),
      );
      final reading = _toReading(position);
      _lastKnownReading = reading;
      return reading;
    } catch (error, stackTrace) {
      throw _mapLocationError(error, stackTrace);
    }
  }

  /// Reads the OS last known position without prompting for permissions.
  Future<LocationReading?> getLastKnownReading() async {
    try {
      final permission = await _adapter.checkPermission();
      final isPermitted = permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
      if (!isPermitted) {
        return _lastKnownReading;
      }

      final position = await _adapter.getLastKnownPosition();
      if (position == null ||
          !_hasValidLatLng(position.latitude, position.longitude)) {
        return _lastKnownReading;
      }

      final reading = _toReading(
        position,
        capturedAtUtc: position.timestamp.toUtc(),
      );
      _lastKnownReading ??= reading;
      return reading;
    } catch (_) {
      return _lastKnownReading;
    }
  }

  /// Warms up GPS in the background only when location permission is already granted.
  Future<LocationReading?> warmUpIfPermitted({
    Duration timeout = const Duration(seconds: 6),
  }) async {
    try {
      final serviceEnabled = await _adapter.isLocationServiceEnabled();
      final permission = await _adapter.checkPermission();
      final isPermitted = permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
      if (!isPermitted) {
        return _lastKnownReading;
      }

      if (serviceEnabled) {
        try {
          final position = await _adapter.getCurrentPosition(
            LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: timeout,
            ),
          );
          final reading = _toReading(position);
          _lastKnownReading = reading;
          return reading;
        } catch (_) {
          // Fall back to OS cached fix when active GPS times out indoors.
        }
      }

      await getLastKnownReading();
      return _lastKnownReading;
    } catch (_) {
      return _lastKnownReading;
    }
  }

  /// Resolves the most reliable coordinates for SOS in strict freshness and fallback order.
  Future<ResolvedSosLocation> resolveReliableSosCoordinates({
    LocationReading? candidateReading,
    required double fallbackLatitude,
    required double fallbackLongitude,
    Duration maxFreshAge = const Duration(seconds: 15),
    double maxGoodAccuracyMeters = 50.0,
    Duration activeTimeout = const Duration(seconds: 6),
  }) async {
    final fresherCandidate = _pickFresherReading(
      candidateReading,
      _lastKnownReading,
    );
    if (fresherCandidate != null) {
      final age = _clock()
          .toUtc()
          .difference(fresherCandidate.capturedAtUtc.toUtc());
      if (age <= maxFreshAge &&
          fresherCandidate.accuracyMeters <= maxGoodAccuracyMeters) {
        recordReading(fresherCandidate);
        return ResolvedSosLocation(
          latitude: fresherCandidate.latitude,
          longitude: fresherCandidate.longitude,
          source: SosLocationSource.liveFresh,
          reading: fresherCandidate,
        );
      }
    }

    try {
      final activeReading = await getCurrentReading(timeout: activeTimeout);
      return ResolvedSosLocation(
        latitude: activeReading.latitude,
        longitude: activeReading.longitude,
        source: SosLocationSource.activeGpsFix,
        reading: activeReading,
      );
    } catch (_) {
      final sessionCached = _pickFresherReading(
        candidateReading,
        _lastKnownReading,
      );
      if (sessionCached != null) {
        recordReading(sessionCached);
        return ResolvedSosLocation(
          latitude: sessionCached.latitude,
          longitude: sessionCached.longitude,
          source: SosLocationSource.sessionLastKnown,
          reading: sessionCached,
        );
      }

      final osReading = await getLastKnownReading();
      if (osReading != null) {
        return ResolvedSosLocation(
          latitude: osReading.latitude,
          longitude: osReading.longitude,
          source: SosLocationSource.osLastKnown,
          reading: osReading,
        );
      }

      return ResolvedSosLocation(
        latitude: fallbackLatitude,
        longitude: fallbackLongitude,
        source: SosLocationSource.fallbackWithoutGps,
        reading: null,
      );
    }
  }

  /// Streams continuous high-accuracy GPS readings for patrol map and camera preview strips.
  Stream<LocationReading> watchReadings({
    int distanceFilterMeters = 5,
  }) async* {
    try {
      await ensureLocationReady();
      yield* _adapter
          .getPositionStream(
            LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: distanceFilterMeters,
            ),
          )
          .map((position) {
        final reading = _toReading(position);
        _lastKnownReading = reading;
        return reading;
      }).handleError((Object error, StackTrace stackTrace) {
        throw _mapLocationError(error, stackTrace);
      });
    } catch (error, stackTrace) {
      throw _mapLocationError(error, stackTrace);
    }
  }

  LocationReading? _pickFresherReading(
    LocationReading? first,
    LocationReading? second,
  ) {
    final validFirst =
        first != null && _hasValidLatLng(first.latitude, first.longitude)
            ? first
            : null;
    final validSecond =
        second != null && _hasValidLatLng(second.latitude, second.longitude)
            ? second
            : null;
    if (validFirst == null) {
      return validSecond;
    }
    if (validSecond == null) {
      return validFirst;
    }
    if (validSecond.capturedAtUtc
        .toUtc()
        .isAfter(validFirst.capturedAtUtc.toUtc())) {
      return validSecond;
    }
    return validFirst;
  }

  LocationReading _toReading(
    Position position, {
    DateTime? capturedAtUtc,
  }) {
    return LocationReading(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy.isFinite && position.accuracy >= 0
          ? position.accuracy
          : 999.0,
      isMocked: position.isMocked,
      capturedAtUtc: (capturedAtUtc ?? _clock()).toUtc(),
      monotonicMs: _stopwatch.elapsedMilliseconds,
    );
  }

  AppFailure _mapLocationError(Object error, StackTrace stackTrace) {
    if (error is AppFailure) {
      return error;
    }
    if (error is LocationServiceDisabledException) {
      return PermissionFailure(
        message: 'Layanan lokasi GPS tidak aktif.',
        code: 'LOCATION_SERVICE_DISABLED',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (error is PermissionDeniedException) {
      return PermissionFailure(
        message: 'Izin lokasi ditolak oleh sistem.',
        code: 'LOCATION_PERMISSION_DENIED',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (error is TimeoutException) {
      return NetworkFailure(
        message:
            'Sinyal GPS belum terkunci dalam batas waktu. Pindah ke area terbuka lalu coba lagi.',
        code: 'LOCATION_TIMEOUT',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return AppFailure.fromException(error, stackTrace);
  }
}
