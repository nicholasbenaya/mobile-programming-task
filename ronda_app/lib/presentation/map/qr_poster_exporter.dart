import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:share_plus/share_plus.dart';

/// Abstraction for exporting printable QR posters as PDF or PNG via OS share sheet.
abstract interface class QrPosterExporter {
  Future<void> sharePdfPoster({
    required Site site,
    required Checkpoint checkpoint,
    required CheckpointQrPayload payload,
  });

  Future<void> sharePngPoster({
    required Site site,
    required Checkpoint checkpoint,
    required Uint8List pngBytes,
  });
}

const PdfColor _pdfBrandNavy = PdfColor.fromInt(0xFF153243);
const PdfColor _pdfAccentAmber = PdfColor.fromInt(0xFFF59E0B);
const PdfColor _pdfInkPrimary = PdfColor.fromInt(0xFF0F172A);
const PdfColor _pdfInkSecondary = PdfColor.fromInt(0xFF475569);
const PdfColor _pdfBorderHairline = PdfColor.fromInt(0xFFCBD5E1);

/// Builds an A4-ready vector PDF poster containing site metadata and signed QR code.
Future<Uint8List> buildCheckpointPosterPdfBytes({
  required Site site,
  required Checkpoint checkpoint,
  required CheckpointQrPayload payload,
}) async {
  final doc = pw.Document(
    title: 'Poster QR ${checkpoint.code} - ${site.name}',
    author: 'RondaDigital',
  );
  final coords = ForensicStrip.formatCoordinates(
    checkpoint.latitude,
    checkpoint.longitude,
  );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _pdfBrandNavy, width: 2),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
        ),
        padding: const pw.EdgeInsets.all(28),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              color: _pdfBrandNavy,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 14,
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'RONDADIGITAL',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'TITIK PATROLI RESMI',
                    style: const pw.TextStyle(
                      color: _pdfAccentAmber,
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              site.name,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: _pdfInkPrimary,
              ),
            ),
            if (site.addressSummary.trim().isNotEmpty) ...[
              pw.SizedBox(height: 4),
              pw.Text(
                site.addressSummary,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 11, color: _pdfInkSecondary),
              ),
            ],
            pw.SizedBox(height: 24),
            pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: _pdfBorderHairline, width: 1.5),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: payload.qrPayload,
                  width: 240,
                  height: 240,
                ),
              ),
            ),
            pw.SizedBox(height: 24),
            pw.Text(
              checkpoint.code,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 28,
                fontWeight: pw.FontWeight.bold,
                color: _pdfBrandNavy,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              checkpoint.name,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: _pdfInkPrimary,
              ),
            ),
            if (checkpoint.description.trim().isNotEmpty) ...[
              pw.SizedBox(height: 6),
              pw.Text(
                checkpoint.description,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 11, color: _pdfInkSecondary),
              ),
            ],
            pw.Spacer(),
            pw.Divider(color: _pdfBorderHairline),
            pw.SizedBox(height: 8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Koordinat: $coords',
                  style: const pw.TextStyle(fontSize: 10),
                ),
                pw.Text(
                  'Radius: ${checkpoint.radiusMeters} m | Token v${payload.qrTokenVersion}',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Pindai kode QR ini melalui aplikasi RondaDigital dan ambil foto lokasi secara langsung.',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 10, color: _pdfInkSecondary),
            ),
          ],
        ),
      ),
    ),
  );

  return doc.save();
}

class SharePlusQrPosterExporter implements QrPosterExporter {
  const SharePlusQrPosterExporter();

  @override
  Future<void> sharePdfPoster({
    required Site site,
    required Checkpoint checkpoint,
    required CheckpointQrPayload payload,
  }) async {
    final bytes = await buildCheckpointPosterPdfBytes(
      site: site,
      checkpoint: checkpoint,
      payload: payload,
    );
    final dir = await getTemporaryDirectory();
    final safeCode = checkpoint.code.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File(p.join(dir.path, 'qr_poster_$safeCode.pdf'));
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
        subject: 'Poster QR ${checkpoint.code} (${site.name})',
        text: 'Poster QR pos patroli ${checkpoint.name} (${checkpoint.code}).',
      ),
    );
  }

  @override
  Future<void> sharePngPoster({
    required Site site,
    required Checkpoint checkpoint,
    required Uint8List pngBytes,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeCode = checkpoint.code.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File(p.join(dir.path, 'qr_poster_$safeCode.png'));
    await file.writeAsBytes(pngBytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'image/png')],
        subject: 'Poster QR ${checkpoint.code} (${site.name})',
        text: 'Gambar poster QR pos patroli ${checkpoint.name}.',
      ),
    );
  }
}
