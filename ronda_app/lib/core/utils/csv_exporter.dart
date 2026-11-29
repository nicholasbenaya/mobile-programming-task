import 'dart:convert';
import 'dart:typed_data';

import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/sos_event.dart';

/// Pure-Dart RFC 4180 CSV exporter with spreadsheet formula-injection protection.
abstract final class CsvExporter {
  static final RegExp _numericLiteralPattern = RegExp(r'^-?\d+(\.\d+)?$');
  static final RegExp _slugStripPattern = RegExp(r'[^a-z0-9]+');

  /// Escapes a single CSV cell per RFC 4180 while keeping numeric coordinates intact.
  static String escapeCell(String value) {
    var sanitized = value;
    if (sanitized.isNotEmpty) {
      final first = sanitized[0];
      final looksLikeFormula = first == '=' ||
          first == '+' ||
          first == '@' ||
          first == '\t' ||
          first == '\r' ||
          (first == '-' && !_numericLiteralPattern.hasMatch(sanitized.trim()));
      if (looksLikeFormula) {
        sanitized = "'$sanitized";
      }
    }

    final needsQuotes = sanitized.contains(',') ||
        sanitized.contains('"') ||
        sanitized.contains('\n') ||
        sanitized.contains('\r');
    if (!needsQuotes) {
      return sanitized;
    }
    return '"${sanitized.replaceAll('"', '""')}"';
  }

  /// Builds UTF-8 RFC 4180 CSV bytes (optionally prefixed with UTF-8 BOM for spreadsheet apps).
  static Uint8List buildCsvBytes({
    required List<String> headers,
    required List<List<String>> rows,
    bool includeUtf8Bom = true,
  }) {
    final buffer = StringBuffer();
    if (includeUtf8Bom) {
      buffer.write('\uFEFF');
    }
    buffer
      ..write(headers.map(escapeCell).join(','))
      ..write('\r\n');
    for (final row in rows) {
      buffer
        ..write(row.map(escapeCell).join(','))
        ..write('\r\n');
    }
    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  /// Exports monthly patrol check-ins with full forensic and audit metadata.
  static ExportFileResult exportPatrolCheckinsCsv({
    required String siteName,
    required int year,
    required int month,
    required List<PatrolCheckin> checkins,
  }) {
    const headers = <String>[
      'Waktu Foto (UTC)',
      'Waktu Server (UTC)',
      'Kode Pos',
      'Nama Pos',
      'Petugas',
      'Status Efektif',
      'Status Otomatis',
      'Status Manual',
      'Alasan Flag',
      'Jarak (m)',
      'Akurasi GPS (m)',
      'Fake GPS',
      'Mode Offline',
      'Lintang',
      'Bujur',
      'SHA-256 Foto',
      'Catatan Petugas',
      'Catatan Audit Admin',
    ];

    final rows = checkins
        .map(
          (c) => <String>[
            c.capturedAtClient.toUtc().toIso8601String(),
            c.syncedAtServer.toUtc().toIso8601String(),
            c.checkpointCode ?? c.checkpointId,
            c.checkpointName ?? '',
            c.officerName ?? c.officerId,
            c.effectiveStatus.value,
            c.autoStatus.value,
            c.manualStatus?.value ?? '',
            c.flagReasons.map((r) => r.value).join('; '),
            c.distanceMeters.toStringAsFixed(1),
            c.accuracyMeters.toStringAsFixed(1),
            c.isMocked ? 'YA' : 'TIDAK',
            c.isOfflineSubmission ? 'OFFLINE' : 'ONLINE',
            c.latitude.toStringAsFixed(6),
            c.longitude.toStringAsFixed(6),
            c.photoSha256,
            c.officerNote,
            c.reviewNote ?? '',
          ],
        )
        .toList(growable: false);

    return ExportFileResult(
      fileName: _buildFileName(
        prefix: 'rekap_patroli',
        siteName: siteName,
        year: year,
        month: month,
        extension: 'csv',
      ),
      mimeType: 'text/csv',
      bytes: buildCsvBytes(headers: headers, rows: rows),
    );
  }

  /// Exports non-SOS incident reports for a monthly period.
  static ExportFileResult exportIncidentReportsCsv({
    required String siteName,
    required int year,
    required int month,
    required List<IncidentReport> reports,
  }) {
    const headers = <String>[
      'Waktu Dibuat (UTC)',
      'Kategori',
      'Judul',
      'Deskripsi',
      'Pelapor',
      'Status',
      'Penanggung Jawab',
      'Catatan Penyelesaian',
      'Lintang',
      'Bujur',
    ];

    final rows = reports
        .map(
          (r) => <String>[
            r.createdAt.toUtc().toIso8601String(),
            r.category.value,
            r.title,
            r.description,
            r.reporterName ?? r.reporterId,
            r.status.value,
            r.handledByName ?? (r.handledBy ?? ''),
            r.resolutionNote ?? '',
            r.latitude.toStringAsFixed(6),
            r.longitude.toStringAsFixed(6),
          ],
        )
        .toList(growable: false);

    return ExportFileResult(
      fileName: _buildFileName(
        prefix: 'rekap_laporan',
        siteName: siteName,
        year: year,
        month: month,
        extension: 'csv',
      ),
      mimeType: 'text/csv',
      bytes: buildCsvBytes(headers: headers, rows: rows),
    );
  }

  /// Exports SOS emergency history for a monthly period.
  static ExportFileResult exportSosHistoryCsv({
    required String siteName,
    required int year,
    required int month,
    required List<SosEvent> sosEvents,
  }) {
    const headers = <String>[
      'Waktu Dipicu (UTC)',
      'Kategori',
      'Status',
      'Pelapor',
      'Penanggap',
      'Waktu Tanggap (detik)',
      'Dieskalasi',
      'Catatan Alamat',
      'Catatan Penyelesaian',
      'Alasan Batal',
    ];

    final rows = sosEvents
        .map(
          (e) => <String>[
            e.triggeredAt.toUtc().toIso8601String(),
            e.category.value,
            e.status.value,
            e.reporterName ?? e.reporterId,
            e.responderName ?? (e.responderId ?? ''),
            e.responseDuration != null
                ? e.responseDuration!.inSeconds.toString()
                : '',
            e.isEscalated ? 'YA' : 'TIDAK',
            e.addressNote,
            e.resolutionNote ?? '',
            e.cancelReason ?? '',
          ],
        )
        .toList(growable: false);

    return ExportFileResult(
      fileName: _buildFileName(
        prefix: 'rekap_sos',
        siteName: siteName,
        year: year,
        month: month,
        extension: 'csv',
      ),
      mimeType: 'text/csv',
      bytes: buildCsvBytes(headers: headers, rows: rows),
    );
  }

  static String _buildFileName({
    required String prefix,
    required String siteName,
    required int year,
    required int month,
    required String extension,
  }) {
    final slug = siteName
        .trim()
        .toLowerCase()
        .replaceAll(_slugStripPattern, '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final safeSlug = slug.isEmpty ? 'wilayah' : slug;
    final mm = month.toString().padLeft(2, '0');
    return '${prefix}_${safeSlug}_${year}_$mm.$extension';
  }
}
