import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/compliance.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:share_plus/share_plus.dart';

/// Abstraction for sharing exported CSV or PDF files via the native OS share sheet.
abstract interface class ExportFileSharer {
  Future<void> shareExportFile(
    ExportFileResult file, {
    String? subject,
    String? text,
  });
}

/// Callback signature used by [SharePlusExportSharer] to allow deterministic testing.
typedef ShareFileLauncher = Future<void> Function({
  required String filePath,
  required String fileName,
  required String mimeType,
  String? subject,
  String? text,
});

/// Writes an [ExportFileResult] to temporary storage and opens the native share sheet via `share_plus`.
class SharePlusExportSharer implements ExportFileSharer {
  SharePlusExportSharer({
    Future<Directory> Function()? tempDirectoryProvider,
    ShareFileLauncher? shareLauncher,
  })  : _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
        _shareLauncher = shareLauncher ?? _defaultShareLauncher;

  final Future<Directory> Function() _tempDirectoryProvider;
  final ShareFileLauncher _shareLauncher;

  static Future<void> _defaultShareLauncher({
    required String filePath,
    required String fileName,
    required String mimeType,
    String? subject,
    String? text,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile(
            filePath,
            mimeType: mimeType,
            name: fileName,
          ),
        ],
        subject: subject ?? fileName,
        text: text,
      ),
    );
  }

  @override
  Future<void> shareExportFile(
    ExportFileResult file, {
    String? subject,
    String? text,
  }) async {
    final directory = await _tempDirectoryProvider();
    final safeFileName = p.basename(file.fileName).replaceAll(
          RegExp(r'[^A-Za-z0-9._-]'),
          '_',
        );
    final targetPath = p.join(
      directory.path,
      safeFileName.isEmpty ? 'ronda_export.bin' : safeFileName,
    );
    final tempFile = File(targetPath);
    await tempFile.writeAsBytes(file.bytes, flush: true);

    await _shareLauncher(
      filePath: tempFile.path,
      fileName: file.fileName,
      mimeType: file.mimeType,
      subject: subject,
      text: text,
    );
  }
}

/// Pure-Dart monthly compliance PDF summary generator using lightweight `package:pdf`.
abstract final class PdfReportGenerator {
  static const List<String> _indonesianMonths = <String>[
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static const PdfColor _navyPrimary = PdfColor.fromInt(0xFF153243);
  static const PdfColor _slateText = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _mutedText = PdfColor.fromInt(0xFF475569);
  static const PdfColor _surfaceSubtle = PdfColor.fromInt(0xFFF4F6F8);
  static const PdfColor _borderColor = PdfColor.fromInt(0xFFCBD5E1);

  /// Generates an A4 monthly compliance PDF strictly from persisted summary and check-in data.
  static Future<ExportFileResult> generateMonthlySummaryPdf({
    required String siteName,
    required MonthlyComplianceSummary summary,
    List<PatrolCheckin> recentCheckins = const <PatrolCheckin>[],
    DateTime? generatedAtUtc,
  }) async {
    final monthName = (summary.month >= 1 && summary.month <= 12)
        ? _indonesianMonths[summary.month - 1]
        : summary.month.toString();
    final safeSlug = _slugify(siteName, fallback: 'wilayah');
    final mm = summary.month.toString().padLeft(2, '0');

    return _generateSummaryPdfInternal(
      siteName: siteName,
      periodLabel: '$monthName ${summary.year}',
      summaryTitle: 'Ringkasan Kepatuhan Bulanan',
      fileName: 'laporan_bulanan_${safeSlug}_${summary.year}_$mm.pdf',
      summary: summary,
      recentCheckins: recentCheckins,
      generatedAtUtc: generatedAtUtc,
    );
  }

  /// Generates a lightweight A4 compliance PDF for monthly or on-demand ranges
  /// (today, active shift, or custom range) without embedding raw photos.
  static Future<ExportFileResult> generatePeriodSummaryPdf({
    required String siteName,
    required CompliancePeriodRange period,
    required MonthlyComplianceSummary summary,
    List<PatrolCheckin> recentCheckins = const <PatrolCheckin>[],
    DateTime? generatedAtUtc,
  }) async {
    if (period.preset == CompliancePeriodPreset.monthly &&
        period.year != null &&
        period.month != null) {
      return generateMonthlySummaryPdf(
        siteName: siteName,
        summary: summary,
        recentCheckins: recentCheckins,
        generatedAtUtc: generatedAtUtc,
      );
    }

    final safeSlug = _slugify(siteName, fallback: 'wilayah');
    final startYmd = _formatUtcDateCompact(period.startUtc);
    final endInclusive = period.endUtcExclusive.subtract(
      const Duration(milliseconds: 1),
    );
    final endYmd = _formatUtcDateCompact(endInclusive);
    final rangeTag = startYmd == endYmd ? startYmd : '${startYmd}_$endYmd';
    final periodLabel = _pdfSafeText(
      period.label.trim().isNotEmpty
          ? period.label
          : '${_formatUtcTimestamp(period.startUtc)} - ${_formatUtcTimestamp(period.endUtcExclusive)}',
    );

    return _generateSummaryPdfInternal(
      siteName: siteName,
      periodLabel: periodLabel,
      summaryTitle: 'Ringkasan Kepatuhan Patroli',
      fileName: 'laporan_patroli_${safeSlug}_${period.preset.value}_$rangeTag.pdf',
      summary: summary,
      recentCheckins: recentCheckins,
      generatedAtUtc: generatedAtUtc,
    );
  }

  static Future<ExportFileResult> _generateSummaryPdfInternal({
    required String siteName,
    required String periodLabel,
    required String summaryTitle,
    required String fileName,
    required MonthlyComplianceSummary summary,
    required List<PatrolCheckin> recentCheckins,
    DateTime? generatedAtUtc,
  }) async {
    final timestamp = (generatedAtUtc ?? DateTime.now().toUtc()).toUtc();
    final safeSiteName = _pdfSafeText(
      siteName.trim().isEmpty ? 'Wilayah Patroli' : siteName,
    );
    final safePeriodLabel = _pdfSafeText(periodLabel);

    final baseFont = pw.Font.helvetica();
    final boldFont = pw.Font.helveticaBold();
    final monoFont = pw.Font.courier();

    final doc = pw.Document(
      title: 'Laporan Patroli $safeSiteName ($safePeriodLabel)',
      author: 'RondaDigital',
    );

    final completionLabel = summary.shiftCompletionRate == null
        ? 'Belum ada jadwal'
        : '${(summary.shiftCompletionRate! * 100).toStringAsFixed(1)}%';
    final roundCompletionLabel = summary.roundCompletionRate == null
        ? null
        : '${summary.completedRounds} / ${summary.totalRoundsEvaluated} (${(summary.roundCompletionRate! * 100).toStringAsFixed(1)}%)';
    final medianSosLabel = formatDurationSeconds(summary.medianSosResponseSeconds);
    final avgSosLabel = formatDurationSeconds(summary.averageSosResponseSeconds);

    final lateOrDelayedCount = recentCheckins.where((c) {
      return c.flagReasons.contains(CheckinFlagReason.outsideShiftWindow) ||
          c.flagReasons.contains(CheckinFlagReason.offlineDelayOrClockSkew);
    }).length;
    final onTimeCount = recentCheckins.length - lateOrDelayedCount;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(
          base: baseFont,
          bold: boldFont,
        ),
        header: (context) => _buildHeader(
          siteName: safeSiteName,
          periodLabel: safePeriodLabel,
          generatedAtIso: timestamp.toIso8601String(),
          monoFont: monoFont,
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 12),
          child: pw.Text(
            'RondaDigital | Halaman ${context.pageNumber} dari ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: _mutedText),
          ),
        ),
        build: (context) => <pw.Widget>[
          pw.SizedBox(height: 14),
          _sectionTitle(summaryTitle),
          pw.SizedBox(height: 8),
          _buildKeyMetricsTable(
            summary: summary,
            completionLabel: completionLabel,
            roundCompletionLabel: roundCompletionLabel,
            medianSosLabel: medianSosLabel,
            avgSosLabel: avgSosLabel,
            onTimeCheckins: recentCheckins.isEmpty ? null : onTimeCount,
            lateOrDelayedCheckins: recentCheckins.isEmpty ? null : lateOrDelayedCount,
          ),
          if (summary.roundBuckets.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            _sectionTitle(
              'Rekap Kepatuhan Ronde (2j Normal / 1j Rawan, Maks. 45)',
            ),
            pw.SizedBox(height: 8),
            _buildRoundBucketsTable(
              summary.roundBuckets.take(45).toList(growable: false),
              monoFont: monoFont,
            ),
          ],
          pw.SizedBox(height: 18),
          _sectionTitle('Kinerja per Petugas'),
          pw.SizedBox(height: 8),
          if (summary.officerStats.isEmpty)
            _emptyNotice('Belum ada aktivitas patroli atau jadwal pada periode ini.')
          else
            _buildOfficerTable(summary.officerStats),
          pw.SizedBox(height: 18),
          _sectionTitle('Cuplikan Log Forensik Check-In (Maks. 30 Terbaru)'),
          pw.SizedBox(height: 8),
          if (recentCheckins.isEmpty)
            _emptyNotice('Belum ada check-in patroli tercatat pada periode ini.')
          else
            _buildCheckinExcerptTable(
              recentCheckins.take(30).toList(growable: false),
              monoFont: monoFont,
            ),
        ],
      ),
    );

    final bytes = await doc.save();
    return ExportFileResult(
      fileName: fileName,
      mimeType: 'application/pdf',
      bytes: bytes,
    );
  }

  /// Formats a duration in seconds cleanly without rounding overflow (e.g., never `1 mnt 60 dtk`).
  static String formatDurationSeconds(double? seconds) {
    if (seconds == null || !seconds.isFinite || seconds < 0) {
      return 'N/A';
    }
    final totalSeconds = seconds.round();
    if (totalSeconds < 60) {
      return '$totalSeconds dtk';
    }
    final mins = totalSeconds ~/ 60;
    final rem = totalSeconds % 60;
    return '$mins mnt $rem dtk';
  }

  static pw.Widget _buildHeader({
    required String siteName,
    required String periodLabel,
    required String generatedAtIso,
    required pw.Font monoFont,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _navyPrimary,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'RONDADIGITAL',
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Laporan Rekap Patroli: $siteName',
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Periode: $periodLabel',
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 12),
          pw.Text(
            'Dicetak (UTC):\n$generatedAtIso',
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              font: monoFont,
              color: PdfColors.white,
              fontSize: 8,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionTitle(String text) {
    return pw.Text(
      text,
      style: const pw.TextStyle(
        fontSize: 12,
        fontWeight: pw.FontWeight.bold,
        color: _slateText,
      ),
    );
  }

  static pw.Widget _emptyNotice(String message) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _surfaceSubtle,
        border: pw.Border.all(color: _borderColor, width: 0.75),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Text(
        message,
        style: const pw.TextStyle(fontSize: 9.5, color: _mutedText),
      ),
    );
  }

  static pw.Widget _buildKeyMetricsTable({
    required MonthlyComplianceSummary summary,
    required String completionLabel,
    String? roundCompletionLabel,
    required String medianSosLabel,
    required String avgSosLabel,
    int? onTimeCheckins,
    int? lateOrDelayedCheckins,
  }) {
    final rows = <List<String>>[
      [
        'Shift Terjadwal / Selesai',
        '${summary.totalScheduledShifts} / ${summary.completedShifts} ($completionLabel)',
      ],
      if (roundCompletionLabel != null)
        ['Ronde Kolektif Selesai (2j/1j)', roundCompletionLabel],
      ['Total Check-In Tercatat', '${summary.totalCheckins}'],
      if (onTimeCheckins != null && lateOrDelayedCheckins != null)
        [
          'Check-In Tepat Waktu / Di Luar Jadwal',
          '$onTimeCheckins / $lateOrDelayedCheckins',
        ],
      ['Check-In Terverifikasi (Efektif)', '${summary.verifiedCheckins}'],
      ['Check-In Perlu Tinjauan (Flagged)', '${summary.flaggedCheckins}'],
      ['Check-In Ditolak (Otomatis / Manual)', '${summary.rejectedCheckins}'],
      [
        'Override Manual Admin (Setuju / Tolak)',
        '${summary.manualApprovedOverrides} / ${summary.manualRejectedOverrides}',
      ],
      [
        'Laporan Insiden (Terbuka / Selesai)',
        '${summary.openIncidentReports} / ${summary.resolvedIncidentReports}',
      ],
      ['Total Kejadian SOS', '${summary.totalSosEvents}'],
      [
        'Waktu Tanggap SOS (Median / Rata-rata)',
        '$medianSosLabel / $avgSosLabel',
      ],
    ];

    return pw.TableHelper.fromTextArray(
      headers: const ['Indikator Operasional', 'Nilai Tercatat'],
      data: rows,
      headerStyle: const pw.TextStyle(
        fontSize: 9.5,
        fontWeight: pw.FontWeight.bold,
        color: _slateText,
      ),
      headerDecoration: const pw.BoxDecoration(color: _surfaceSubtle),
      cellStyle: const pw.TextStyle(fontSize: 9.5, color: _slateText),
      border: pw.TableBorder.all(color: _borderColor, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.2),
        1: pw.FlexColumnWidth(1.8),
      },
    );
  }

  static pw.Widget _buildRoundBucketsTable(
    List<RoundComplianceBucket> buckets, {
    required pw.Font monoFont,
  }) {
    final data = buckets.map((b) {
      final ratePct = b.completionRate == null
          ? 'N/A'
          : '${(b.completionRate! * 100).round()}%';
      final mode = b.isPeakNight
          ? (b.kentonganIndex != null ? 'Rawan (${b.kentonganIndex}x)' : 'Rawan 1j')
          : 'Normal 2j';
      return <String>[
        _pdfSafeText(b.label),
        mode,
        '${b.verifiedTargetCount}/${b.totalTargetCount}',
        '${b.missedTargetCount}',
        ratePct,
      ];
    }).toList(growable: false);

    return pw.TableHelper.fromTextArray(
      headers: const ['Jendela Ronde', 'Mode', 'Terverifikasi', 'Terlewat', 'Rasio'],
      data: data,
      headerStyle: const pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: _slateText,
      ),
      headerDecoration: const pw.BoxDecoration(color: _surfaceSubtle),
      cellStyle: pw.TextStyle(font: monoFont, fontSize: 8, color: _slateText),
      border: pw.TableBorder.all(color: _borderColor, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
    );
  }

  static pw.Widget _buildOfficerTable(List<OfficerComplianceStat> stats) {
    final data = stats
        .map(
          (s) => <String>[
            _pdfSafeText(s.officerName),
            '${s.scheduledShifts}',
            '${s.verifiedCheckins}',
            '${s.flaggedCheckins}',
            '${s.rejectedCheckins}',
          ],
        )
        .toList(growable: false);

    return pw.TableHelper.fromTextArray(
      headers: const ['Petugas', 'Shift', 'Terverifikasi', 'Flagged', 'Ditolak'],
      data: data,
      headerStyle: const pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: _slateText,
      ),
      headerDecoration: const pw.BoxDecoration(color: _surfaceSubtle),
      cellStyle: const pw.TextStyle(fontSize: 9, color: _slateText),
      border: pw.TableBorder.all(color: _borderColor, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    );
  }

  static pw.Widget _buildCheckinExcerptTable(
    List<PatrolCheckin> checkins, {
    required pw.Font monoFont,
  }) {
    final data = checkins
        .map(
          (c) => <String>[
            _formatUtcTimestamp(c.capturedAtClient),
            _pdfSafeText(
              c.checkpointCode ??
                  (c.isEmptyHouseCheckin
                      ? (c.emptyHouseLabel ?? 'Rumah Kosong')
                      : _shortId(c.checkpointId)),
            ),
            _pdfSafeText(c.officerName ?? _shortId(c.officerId)),
            '${c.distanceMeters.toStringAsFixed(1)} m',
            c.effectiveStatus.value,
          ],
        )
        .toList(growable: false);

    return pw.TableHelper.fromTextArray(
      headers: const ['Waktu (UTC)', 'Pos', 'Petugas', 'Jarak', 'Status'],
      data: data,
      headerStyle: const pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: _slateText,
      ),
      headerDecoration: const pw.BoxDecoration(color: _surfaceSubtle),
      cellStyle: pw.TextStyle(font: monoFont, fontSize: 8, color: _slateText),
      border: pw.TableBorder.all(color: _borderColor, width: 0.5),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
    );
  }

  static String _formatUtcTimestamp(DateTime dt) {
    final utc = dt.toUtc();
    final yyyy = utc.year.toString().padLeft(4, '0');
    final mm = utc.month.toString().padLeft(2, '0');
    final dd = utc.day.toString().padLeft(2, '0');
    final hh = utc.hour.toString().padLeft(2, '0');
    final min = utc.minute.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd $hh:$min';
  }

  static String _shortId(String id) {
    return id.length <= 8 ? id : id.substring(0, 8);
  }

  static String _slugify(String raw, {required String fallback}) {
    final slug = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.isEmpty ? fallback : slug;
  }

  static String _formatUtcDateCompact(DateTime dt) {
    final utc = dt.toUtc();
    final yyyy = utc.year.toString().padLeft(4, '0');
    final mm = utc.month.toString().padLeft(2, '0');
    final dd = utc.day.toString().padLeft(2, '0');
    return '$yyyy$mm$dd';
  }

  /// Ensures text contains only Latin-1 printable characters supported by built-in Type1 PDF fonts.
  static String _pdfSafeText(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune == 0x2013 || rune == 0x2014) {
        buffer.write('-');
      } else if (rune == 0x2018 || rune == 0x2019) {
        buffer.write("'");
      } else if (rune == 0x201C || rune == 0x201D) {
        buffer.write('"');
      } else if (rune == 0x0A || rune == 0x09 || (rune >= 0x20 && rune <= 0xFF)) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString().trim();
  }
}
