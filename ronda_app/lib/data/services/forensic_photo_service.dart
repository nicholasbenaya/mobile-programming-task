import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ronda_app/core/errors/app_failure.dart';

/// Process-wide monotonic clock shared across photo capture, online submit, and offline sync.
abstract final class MonotonicUptimeClock {
  static final Stopwatch _stopwatch = Stopwatch()..start();
  static final String sessionId =
      '${DateTime.now().toUtc().microsecondsSinceEpoch}-${_stopwatch.hashCode}';

  static int nowMs() => _stopwatch.elapsedMilliseconds;
}

/// Pre-compression EXIF metadata extracted from original camera JPEG bytes.
class ExifMetadata {
  const ExifMetadata({
    this.capturedAtUtc,
    this.latitude,
    this.longitude,
  });

  final DateTime? capturedAtUtc;
  final double? latitude;
  final double? longitude;

  bool get isEmpty =>
      capturedAtUtc == null && latitude == null && longitude == null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExifMetadata &&
          other.capturedAtUtc == capturedAtUtc &&
          other.latitude == latitude &&
          other.longitude == longitude;

  @override
  int get hashCode => Object.hash(capturedAtUtc, latitude, longitude);
}

/// Forensic evidence photo persisted locally after compression and SHA-256 hashing.
class ProcessedForensicPhoto {
  const ProcessedForensicPhoto({
    required this.localFilePath,
    required this.sha256Hex,
    required this.sizeBytes,
    required this.capturedAtUtc,
    required this.monotonicMs,
    this.exifCapturedAt,
    this.exifLat,
    this.exifLng,
  });

  final String localFilePath;
  final String sha256Hex;
  final int sizeBytes;
  final DateTime capturedAtUtc;
  final int monotonicMs;
  final DateTime? exifCapturedAt;
  final double? exifLat;
  final double? exifLng;
}

typedef ImageBytesCompressor = Future<Uint8List?> Function({
  required String sourcePath,
  required int maxDimension,
  required int quality,
});

typedef EvidenceDirectoryProvider = Future<Directory> Function();

/// Captures live camera photos, extracts pre-compression EXIF metadata, compresses
/// JPEG <= 1600px / q78 (<= 2 MB), persists durably, and computes SHA-256 before upload.
class ForensicPhotoService {
  ForensicPhotoService({
    ImagePicker? imagePicker,
    ImageBytesCompressor? compressor,
    EvidenceDirectoryProvider? directoryProvider,
    DateTime Function()? clock,
    Stopwatch? monotonicClock,
    int Function()? monotonicClockMs,
  })  : _imagePicker = imagePicker ?? ImagePicker(),
        _compressor = compressor ?? _defaultCompress,
        _directoryProvider = directoryProvider ?? _defaultEvidenceDirectory,
        _clock = clock ?? _defaultUtcClock,
        _monotonicClockMs = monotonicClockMs ??
            (monotonicClock != null
                ? () => monotonicClock.elapsedMilliseconds
                : MonotonicUptimeClock.nowMs);

  static const int maxLongestEdgePx = 1600;
  static const int defaultJpegQuality = 78;
  static const int fallbackLongestEdgePx = 1280;
  static const int fallbackJpegQuality = 60;
  static const int hardMaxBytes = 2 * 1024 * 1024;
  static const Duration _defaultExifTimezoneOffset = Duration(hours: 7);

  static final RegExp _exifDateTimePattern = RegExp(
    r'^(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})$',
  );
  static final RegExp _exifOffsetPattern = RegExp(
    r'^([+-])(\d{2}):?(\d{2})$',
  );

  final ImagePicker _imagePicker;
  final ImageBytesCompressor _compressor;
  final EvidenceDirectoryProvider _directoryProvider;
  final DateTime Function() _clock;
  final int Function() _monotonicClockMs;

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  static Future<Uint8List?> _defaultCompress({
    required String sourcePath,
    required int maxDimension,
    required int quality,
  }) {
    return FlutterImageCompress.compressWithFile(
      sourcePath,
      minWidth: maxDimension,
      minHeight: maxDimension,
      quality: quality,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
  }

  static Future<Directory> _defaultEvidenceDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final evidenceDir = Directory(p.join(appDir.path, 'ronda_offline_evidence'));
    if (!await evidenceDir.exists()) {
      await evidenceDir.create(recursive: true);
    }
    return evidenceDir;
  }

  /// Computes lowercase 64-character hex SHA-256 digest over raw bytes.
  static String computeSha256Hex(Uint8List bytes) {
    return sha256.convert(bytes).toString().toLowerCase();
  }

  /// Pure-Dart JPEG APP1 EXIF extractor reading `DateTimeOriginal` and GPS lat/lng
  /// before lossy compression strips EXIF segments. Never throws on invalid inputs.
  static ExifMetadata extractExifFromJpegBytes(
    Uint8List bytes, {
    Duration defaultTimezoneOffset = _defaultExifTimezoneOffset,
  }) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) {
      return const ExifMetadata();
    }

    try {
      var offset = 2;
      while (offset < bytes.length) {
        if (bytes[offset] != 0xFF) {
          break;
        }
        while (offset < bytes.length && bytes[offset] == 0xFF) {
          offset++;
        }
        if (offset >= bytes.length) {
          break;
        }

        final marker = bytes[offset++];
        if (marker == 0xDA || marker == 0xD9) {
          break;
        }
        if (marker == 0xD8 ||
            marker == 0x01 ||
            (marker >= 0xD0 && marker <= 0xD7)) {
          continue;
        }
        if (offset + 2 > bytes.length) {
          break;
        }

        final segmentLength = (bytes[offset] << 8) | bytes[offset + 1];
        if (segmentLength < 2 || offset + segmentLength > bytes.length) {
          break;
        }

        final payloadStart = offset + 2;
        final payloadLength = segmentLength - 2;
        if (marker == 0xE1 &&
            payloadLength >= 14 &&
            bytes[payloadStart] == 0x45 &&
            bytes[payloadStart + 1] == 0x78 &&
            bytes[payloadStart + 2] == 0x69 &&
            bytes[payloadStart + 3] == 0x66 &&
            bytes[payloadStart + 4] == 0x00 &&
            bytes[payloadStart + 5] == 0x00) {
          final tiffData = ByteData.sublistView(
            bytes,
            payloadStart + 6,
            payloadStart + payloadLength,
          );
          return _parseTiffExif(
            tiffData,
            defaultTimezoneOffset: defaultTimezoneOffset,
          );
        }

        offset += segmentLength;
      }
    } catch (_) {
      // Malformed EXIF blocks should degrade gracefully without blocking check-in.
    }
    return const ExifMetadata();
  }

  static ExifMetadata _parseTiffExif(
    ByteData tiff, {
    required Duration defaultTimezoneOffset,
  }) {
    if (tiff.lengthInBytes < 8) {
      return const ExifMetadata();
    }

    final b0 = tiff.getUint8(0);
    final b1 = tiff.getUint8(1);
    final Endian endian;
    if (b0 == 0x49 && b1 == 0x49) {
      endian = Endian.little;
    } else if (b0 == 0x4D && b1 == 0x4D) {
      endian = Endian.big;
    } else {
      return const ExifMetadata();
    }

    if (tiff.getUint16(2, endian) != 0x002A) {
      return const ExifMetadata();
    }

    final ifd0Offset = tiff.getUint32(4, endian);
    final ifd0Entries = _readIfdEntries(tiff, ifd0Offset, endian);

    String? dateTimeFallback;
    int? exifIfdOffset;
    int? gpsIfdOffset;

    for (final entry in ifd0Entries) {
      switch (entry.tag) {
        case 0x0132:
          dateTimeFallback = _readAscii(tiff, entry, endian);
        case 0x8769:
          exifIfdOffset = _readUintPointer(tiff, entry, endian);
        case 0x8825:
          gpsIfdOffset = _readUintPointer(tiff, entry, endian);
      }
    }

    String? dateTimeOriginal;
    String? dateTimeDigitized;
    String? offsetTimeOriginal;

    if (exifIfdOffset != null) {
      final exifEntries = _readIfdEntries(tiff, exifIfdOffset, endian);
      for (final entry in exifEntries) {
        switch (entry.tag) {
          case 0x9003:
            dateTimeOriginal = _readAscii(tiff, entry, endian);
          case 0x9004:
            dateTimeDigitized = _readAscii(tiff, entry, endian);
          case 0x9011:
            offsetTimeOriginal = _readAscii(tiff, entry, endian);
        }
      }
    }

    final rawDateString =
        dateTimeOriginal ?? dateTimeDigitized ?? dateTimeFallback;
    final capturedAtUtc = rawDateString != null
        ? _parseExifDateTime(
            rawDateString,
            offsetRaw: offsetTimeOriginal,
            defaultTimezoneOffset: defaultTimezoneOffset,
          )
        : null;

    double? latitude;
    double? longitude;
    if (gpsIfdOffset != null) {
      final gpsEntries = _readIfdEntries(tiff, gpsIfdOffset, endian);
      String? latRef;
      double? latValue;
      String? lngRef;
      double? lngValue;

      for (final entry in gpsEntries) {
        switch (entry.tag) {
          case 0x0001:
            latRef = _readAscii(tiff, entry, endian)?.toUpperCase();
          case 0x0002:
            latValue = _readGpsDms(tiff, entry, endian);
          case 0x0003:
            lngRef = _readAscii(tiff, entry, endian)?.toUpperCase();
          case 0x0004:
            lngValue = _readGpsDms(tiff, entry, endian);
        }
      }

      if (latValue != null && latValue.isFinite) {
        final signedLat = latRef == 'S' ? -latValue.abs() : latValue.abs();
        if (signedLat >= -90.0 && signedLat <= 90.0) {
          latitude = signedLat;
        }
      }
      if (lngValue != null && lngValue.isFinite) {
        final signedLng = lngRef == 'W' ? -lngValue.abs() : lngValue.abs();
        if (signedLng >= -180.0 && signedLng <= 180.0) {
          longitude = signedLng;
        }
      }
    }

    return ExifMetadata(
      capturedAtUtc: capturedAtUtc,
      latitude: latitude,
      longitude: longitude,
    );
  }

  static List<_TiffEntry> _readIfdEntries(
    ByteData tiff,
    int ifdOffset,
    Endian endian,
  ) {
    if (ifdOffset < 0 || ifdOffset + 2 > tiff.lengthInBytes) {
      return const <_TiffEntry>[];
    }
    final count = tiff.getUint16(ifdOffset, endian);
    final entries = <_TiffEntry>[];
    for (var i = 0; i < count; i++) {
      final pos = ifdOffset + 2 + (i * 12);
      if (pos + 12 > tiff.lengthInBytes) {
        break;
      }
      entries.add(
        _TiffEntry(
          tag: tiff.getUint16(pos, endian),
          type: tiff.getUint16(pos + 2, endian),
          count: tiff.getUint32(pos + 4, endian),
          valueFieldPos: pos + 8,
        ),
      );
    }
    return entries;
  }

  static int? _readUintPointer(
    ByteData tiff,
    _TiffEntry entry,
    Endian endian,
  ) {
    if (entry.count < 1 || entry.valueFieldPos + 4 > tiff.lengthInBytes) {
      return null;
    }
    if (entry.type == 4) {
      return tiff.getUint32(entry.valueFieldPos, endian);
    }
    if (entry.type == 3) {
      return tiff.getUint16(entry.valueFieldPos, endian);
    }
    return null;
  }

  static String? _readAscii(
    ByteData tiff,
    _TiffEntry entry,
    Endian endian,
  ) {
    if (entry.type != 2 || entry.count <= 0) {
      return null;
    }
    final dataPos = entry.count <= 4
        ? entry.valueFieldPos
        : tiff.getUint32(entry.valueFieldPos, endian);
    if (dataPos < 0 || dataPos + entry.count > tiff.lengthInBytes) {
      return null;
    }
    final codes = <int>[];
    for (var i = 0; i < entry.count; i++) {
      final byte = tiff.getUint8(dataPos + i);
      if (byte == 0) {
        break;
      }
      codes.add(byte);
    }
    final text = String.fromCharCodes(codes).trim();
    return text.isEmpty ? null : text;
  }

  static double? _readGpsDms(
    ByteData tiff,
    _TiffEntry entry,
    Endian endian,
  ) {
    if ((entry.type != 5 && entry.type != 10) || entry.count < 3) {
      return null;
    }
    final dataPos = tiff.getUint32(entry.valueFieldPos, endian);
    if (dataPos < 0 || dataPos + 24 > tiff.lengthInBytes) {
      return null;
    }
    final parts = <double>[];
    for (var i = 0; i < 3; i++) {
      final base = dataPos + (i * 8);
      final numValue = entry.type == 10
          ? tiff.getInt32(base, endian)
          : tiff.getUint32(base, endian);
      final denValue = entry.type == 10
          ? tiff.getInt32(base + 4, endian)
          : tiff.getUint32(base + 4, endian);
      if (denValue == 0) {
        return null;
      }
      parts.add(numValue / denValue);
    }
    return parts[0] + (parts[1] / 60.0) + (parts[2] / 3600.0);
  }

  static DateTime? _parseExifDateTime(
    String raw, {
    String? offsetRaw,
    required Duration defaultTimezoneOffset,
  }) {
    final match = _exifDateTimePattern.firstMatch(raw.trim());
    if (match == null) {
      return null;
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);
    if (month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31 ||
        hour > 23 ||
        minute > 59 ||
        second > 59) {
      return null;
    }

    var tzOffset = defaultTimezoneOffset;
    if (offsetRaw != null && offsetRaw.trim().isNotEmpty) {
      final trimmedOffset = offsetRaw.trim().toUpperCase();
      if (trimmedOffset == 'Z') {
        tzOffset = Duration.zero;
      } else {
        final offsetMatch = _exifOffsetPattern.firstMatch(trimmedOffset);
        if (offsetMatch != null) {
          final sign = offsetMatch.group(1) == '-' ? -1 : 1;
          final oh = int.parse(offsetMatch.group(2)!);
          final om = int.parse(offsetMatch.group(3)!);
          tzOffset = Duration(minutes: sign * ((oh * 60) + om));
        }
      }
    }

    return DateTime.utc(year, month, day, hour, minute, second)
        .subtract(tzOffset);
  }

  /// Opens the live device camera exclusively (gallery import disabled for patrol check-ins).
  /// Returns `null` if the officer cancels camera capture.
  Future<ProcessedForensicPhoto?> captureLivePhotoAndProcess({
    required String clientEventId,
  }) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 92,
      );
      if (picked == null) {
        return null;
      }
      return await processImageFile(
        sourceFilePath: picked.path,
        clientEventId: clientEventId,
        deleteSourceAfterCopy: true,
      );
    } catch (error, stackTrace) {
      if (error is AppFailure) {
        rethrow;
      }
      throw StorageFailure(
        message: 'Gagal mengambil foto bukti dari kamera perangkat.',
        code: 'CAMERA_CAPTURE_FAILED',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Extracts EXIF metadata pre-compression, compresses [sourceFilePath], enforces
  /// the 2 MB hard cap, persists durably, and computes SHA-256 over final JPEG bytes.
  Future<ProcessedForensicPhoto> processImageFile({
    required String sourceFilePath,
    required String clientEventId,
    bool deleteSourceAfterCopy = false,
  }) async {
    final sourceFile = File(sourceFilePath);
    if (!await sourceFile.exists()) {
      throw const StorageFailure(
        message: 'Berkas foto bukti tidak ditemukan di perangkat.',
        code: 'PHOTO_SOURCE_MISSING',
      );
    }

    try {
      // Read raw camera bytes first so EXIF is preserved before compression strips headers.
      final rawSourceBytes = await sourceFile.readAsBytes();
      final exif = extractExifFromJpegBytes(rawSourceBytes);

      var compressed = await _compressor(
        sourcePath: sourceFilePath,
        maxDimension: maxLongestEdgePx,
        quality: defaultJpegQuality,
      );

      if (compressed == null || compressed.isEmpty) {
        compressed = rawSourceBytes;
      }

      if (compressed.length > hardMaxBytes) {
        final fallback = await _compressor(
          sourcePath: sourceFilePath,
          maxDimension: fallbackLongestEdgePx,
          quality: fallbackJpegQuality,
        );
        if (fallback != null && fallback.isNotEmpty) {
          compressed = fallback;
        }
      }

      if (compressed.isEmpty) {
        throw const ValidationFailure(
          message: 'Foto bukti kosong atau rusak. Ambil ulang foto patroli.',
          code: 'PHOTO_EMPTY',
        );
      }

      if (compressed.length > hardMaxBytes) {
        throw const ValidationFailure(
          message:
              'Ukuran foto melebihi batas maksimal 2 MB setelah kompresi. Ambil ulang foto dengan pencahayaan lebih jelas.',
          code: 'PHOTO_TOO_LARGE',
        );
      }

      final evidenceDir = await _directoryProvider();
      if (!await evidenceDir.exists()) {
        await evidenceDir.create(recursive: true);
      }

      final safeId = clientEventId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final targetPath = p.join(evidenceDir.path, '$safeId.jpg');
      final targetFile = File(targetPath);
      await targetFile.writeAsBytes(compressed, flush: true);

      final digestHex = computeSha256Hex(compressed);
      final capturedAt = _clock().toUtc();
      final monotonicMs = _monotonicClockMs();

      if (deleteSourceAfterCopy &&
          p.normalize(sourceFilePath) != p.normalize(targetPath)) {
        await deleteLocalPhoto(sourceFilePath);
      }

      return ProcessedForensicPhoto(
        localFilePath: targetPath,
        sha256Hex: digestHex,
        sizeBytes: compressed.length,
        capturedAtUtc: capturedAt,
        monotonicMs: monotonicMs,
        exifCapturedAt: exif.capturedAtUtc,
        exifLat: exif.latitude,
        exifLng: exif.longitude,
      );
    } catch (error, stackTrace) {
      if (error is AppFailure) {
        rethrow;
      }
      throw StorageFailure(
        message: 'Gagal memproses dan menyimpan foto bukti secara lokal.',
        code: 'PHOTO_PROCESS_FAILED',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Best-effort cleanup of a temporary local photo once server persistence succeeds.
  Future<void> deleteLocalPhoto(String path) async {
    if (path.trim().isEmpty) {
      return;
    }
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Non-fatal: stale local files should not fail a confirmed server sync.
    }
  }
}

class _TiffEntry {
  const _TiffEntry({
    required this.tag,
    required this.type,
    required this.count,
    required this.valueFieldPos,
  });

  final int tag;
  final int type;
  final int count;
  final int valueFieldPos;
}
