import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/utils/csv_exporter.dart';
import 'package:ronda_app/data/repositories/supabase_compliance_repository.dart';
import 'package:ronda_app/data/services/pdf_report_generator.dart';
import 'package:ronda_app/domain/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeComplianceRemoteDataSource implements ComplianceRemoteDataSource {
  String siteName = 'Perumahan Griya Aman';
  Object? nextError;

  int fetchCheckinsCalls = 0;
  DateTime? lastStartDate;
  DateTime? lastEndDateInclusive;
  DateTime? lastStartUtc;
  DateTime? lastEndUtcExclusive;

  List<Map<String, dynamic>> schedules = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> checkins = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> reports = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> sosEvents = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> profiles = <Map<String, dynamic>>[];

  void _throwIfConfigured() {
    final err = nextError;
    if (err != null) {
      nextError = null;
      throw err;
    }
  }

  @override
  Future<String> fetchSiteName(String siteId) async {
    _throwIfConfigured();
    return siteName;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlySchedules({
    required String siteId,
    required DateTime startDate,
    required DateTime endDateInclusive,
  }) async {
    _throwIfConfigured();
    lastStartDate = startDate;
    lastEndDateInclusive = endDateInclusive;
    return schedules;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlyCheckins({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  }) async {
    _throwIfConfigured();
    fetchCheckinsCalls++;
    lastStartUtc = startUtc;
    lastEndUtcExclusive = endUtcExclusive;
    return checkins;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlyIncidentReports({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  }) async {
    _throwIfConfigured();
    return reports;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMonthlySosEvents({
    required String siteId,
    required DateTime startUtc,
    required DateTime endUtcExclusive,
  }) async {
    _throwIfConfigured();
    return sosEvents;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProfilesByIds(
    List<String> userIds,
  ) async {
    _throwIfConfigured();
    return profiles
        .where((row) => userIds.contains(row['id']))
        .toList(growable: false);
  }
}

void main() {
  group('CsvExporter', () {
    test(
      'escapes RFC 4180 cells and neutralizes formulas without breaking negative GPS coordinates',
      () {
        expect(CsvExporter.escapeCell('plain'), 'plain');
        expect(CsvExporter.escapeCell('Pos 1, Gerbang'), '"Pos 1, Gerbang"');
        expect(
          CsvExporter.escapeCell('Catatan "penting"'),
          '"Catatan ""penting"""',
        );
        expect(CsvExporter.escapeCell('Baris 1\nBaris 2'), '"Baris 1\nBaris 2"');
        expect(CsvExporter.escapeCell('=SUM(A1:A5)'), "'=SUM(A1:A5)");
        expect(CsvExporter.escapeCell('+cmd'), "'+cmd");
        expect(CsvExporter.escapeCell('@calc'), "'@calc");
        expect(CsvExporter.escapeCell('\tindented'), "'\tindented");
        expect(CsvExporter.escapeCell('-7.257500'), '-7.257500');
        expect(CsvExporter.escapeCell('-malicious'), "'-malicious");
      },
    );

    test('exports patrol check-ins to valid UTF-8 RFC 4180 CSV with BOM and CRLF', () {
      final checkin = PatrolCheckin(
        id: 'chk-1',
        clientEventId: 'evt-1',
        siteId: 'site-1',
        checkpointId: 'cp-1',
        officerId: 'off-1',
        qrTokenVersionScanned: 1,
        photoPath: 'site-1/checkins/off-1/evt-1.jpg',
        photoSha256: 'a' * 64,
        capturedAtClient: DateTime.utc(2026, 6, 1, 15, 0),
        syncedAtServer: DateTime.utc(2026, 6, 1, 15, 0, 5),
        latitude: -7.2575,
        longitude: 112.7521,
        accuracyMeters: 10.2,
        distanceMeters: 4.8,
        isMocked: false,
        isOfflineSubmission: false,
        officerNote: 'Aman, gerbang terkunci',
        autoStatus: AutoVerificationStatus.autoVerified,
        flagReasons: const [],
        effectiveStatus: EffectiveCheckinStatus.autoVerified,
        createdAt: DateTime.utc(2026, 6, 1, 15, 0, 5),
        checkpointCode: 'POS-01',
        checkpointName: 'Gerbang Utama',
        officerName: 'Pak Budi',
      );

      final result = CsvExporter.exportPatrolCheckinsCsv(
        siteName: 'Perumahan Griya Aman',
        year: 2026,
        month: 6,
        checkins: [checkin],
      );

      expect(result.fileName, 'rekap_patroli_perumahan_griya_aman_2026_06.csv');
      expect(result.mimeType, 'text/csv');

      // Raw bytes must start with UTF-8 BOM (EF BB BF); Dart's utf8.decode strips it.
      expect(result.bytes.sublist(0, 3), equals(const [0xEF, 0xBB, 0xBF]));
      final decoded = utf8.decode(result.bytes);
      expect(decoded, contains('\r\n'));
      expect(decoded, contains('Waktu Foto (UTC)'));
      expect(decoded, contains('POS-01'));
      expect(decoded, contains('"Aman, gerbang terkunci"'));
      expect(decoded, contains('-7.257500'));
    });

    test('exports incident reports and SOS history CSV with safe fallback filenames', () {
      final report = IncidentReport(
        id: 'rep-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: IncidentCategory.lampuMati,
        title: 'Lampu Jalan Mati',
        description: 'Padam di depan Blok B, gelap',
        photoPath: 'site-1/incidents/res-1/rep-1.jpg',
        latitude: -7.2501,
        longitude: 112.7502,
        status: IncidentStatus.resolved,
        handledBy: 'off-1',
        resolutionNote: 'Sudah diganti teknisi',
        createdAt: DateTime.utc(2026, 6, 5, 10, 0),
        updatedAt: DateTime.utc(2026, 6, 5, 12, 0),
        reporterName: 'Ibu Sari',
        handledByName: 'Pak Andi',
      );

      final reportCsv = CsvExporter.exportIncidentReportsCsv(
        siteName: '   !!!   ',
        year: 2026,
        month: 6,
        reports: [report],
      );
      expect(reportCsv.fileName, 'rekap_laporan_wilayah_2026_06.csv');
      final decodedReport = utf8.decode(reportCsv.bytes);
      expect(decodedReport, contains('Lampu Jalan Mati'));
      expect(decodedReport, contains('Ibu Sari'));
      expect(decodedReport, contains('Pak Andi'));

      final sos = SosEvent(
        id: 'sos-1',
        siteId: 'site-1',
        reporterId: 'res-1',
        category: SosCategory.pencurian,
        latitude: -7.251,
        longitude: 112.751,
        addressNote: 'Blok C No. 4',
        note: 'Orang mencurigakan di pagar',
        status: SosStatus.resolved,
        triggeredAt: DateTime.utc(2026, 6, 6, 20, 0, 0),
        acknowledgedAt: DateTime.utc(2026, 6, 6, 20, 1, 15),
        responderId: 'off-1',
        resolutionNote: 'Situasi aman',
        reporterName: 'Ibu Sari',
        responderName: 'Pak Andi',
      );

      final sosCsv = CsvExporter.exportSosHistoryCsv(
        siteName: 'Klaster Melati',
        year: 2026,
        month: 12,
        sosEvents: [sos],
      );
      expect(sosCsv.fileName, 'rekap_sos_klaster_melati_2026_12.csv');
      final decodedSos = utf8.decode(sosCsv.bytes);
      expect(decodedSos, contains('pencurian'));
      expect(decodedSos, contains(',75,'));
      expect(decodedSos, contains('Blok C No. 4'));
    });
  });

  group('SupabaseComplianceRepository & PdfReportGenerator', () {
    late _FakeComplianceRemoteDataSource remote;
    late SupabaseComplianceRepository repo;

    setUp(() {
      remote = _FakeComplianceRemoteDataSource();
      repo = SupabaseComplianceRepository.withDataSource(
        remoteDataSource: remote,
        clock: () => DateTime.utc(2026, 6, 30, 12, 0),
      );
    });

    test('returns honest zero/null metrics for an empty site month without fabricated stats', () async {
      final summary = await repo.fetchMonthlySummary(
        siteId: 'site-empty',
        year: 2026,
        month: 6,
      );

      expect(summary.totalScheduledShifts, 0);
      expect(summary.completedShifts, 0);
      expect(summary.shiftCompletionRate, isNull);
      expect(summary.totalCheckins, 0);
      expect(summary.verifiedCheckins, 0);
      expect(summary.flaggedCheckins, 0);
      expect(summary.rejectedCheckins, 0);
      expect(summary.manualApprovedOverrides, 0);
      expect(summary.manualRejectedOverrides, 0);
      expect(summary.openIncidentReports, 0);
      expect(summary.resolvedIncidentReports, 0);
      expect(summary.totalSosEvents, 0);
      expect(summary.medianSosResponseSeconds, isNull);
      expect(summary.averageSosResponseSeconds, isNull);
      expect(summary.officerStats, isEmpty);

      final emptyPdf = await PdfReportGenerator.generateMonthlySummaryPdf(
        siteName: 'Wilayah Baru',
        summary: summary,
        generatedAtUtc: DateTime.utc(2026, 6, 30, 12, 0),
      );
      expect(emptyPdf.mimeType, 'application/pdf');
      expect(ascii.decode(emptyPdf.bytes.sublist(0, 5)), '%PDF-');
    });

    test(
      'accurately aggregates shifts, dual-verification check-ins, reports, and median SOS response',
      () async {
        remote.schedules = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 's-1',
            'site_id': 'site-1',
            'officer_id': 'off-1',
            'shift_name': 'Shift Malam',
            'shift_date': '2026-06-01',
            'starts_at': '2026-06-01T15:00:00Z',
            'ends_at': '2026-06-01T23:00:00Z',
            'status': 'completed',
            'created_at': '2026-05-25T00:00:00Z',
            'profiles': <String, dynamic>{'full_name': 'Andi'},
          },
          <String, dynamic>{
            'id': 's-2',
            'site_id': 'site-1',
            'officer_id': 'off-2',
            'shift_name': 'Shift Malam',
            'shift_date': '2026-06-02',
            'starts_at': '2026-06-02T15:00:00Z',
            'ends_at': '2026-06-02T23:00:00Z',
            // Scheduled shift with an approved check-in counts as completed.
            'status': 'scheduled',
            'created_at': '2026-05-25T00:00:00Z',
            'profiles': <String, dynamic>{'full_name': 'Budi'},
          },
          <String, dynamic>{
            'id': 's-3',
            'site_id': 'site-1',
            'officer_id': 'off-2',
            'shift_name': 'Shift Malam',
            'shift_date': '2026-06-03',
            'starts_at': '2026-06-03T15:00:00Z',
            'ends_at': '2026-06-03T23:00:00Z',
            'status': 'absent',
            'created_at': '2026-05-25T00:00:00Z',
            'profiles': <String, dynamic>{'full_name': 'Budi'},
          },
          <String, dynamic>{
            'id': 's-4',
            'site_id': 'site-1',
            'officer_id': 'off-1',
            'shift_name': 'Shift Malam',
            'shift_date': '2026-06-04',
            'starts_at': '2026-06-04T15:00:00Z',
            'ends_at': '2026-06-04T23:00:00Z',
            'status': 'scheduled',
            'created_at': '2026-05-25T00:00:00Z',
            'profiles': <String, dynamic>{'full_name': 'Andi'},
          },
          <String, dynamic>{
            'id': 's-5',
            'site_id': 'site-1',
            'officer_id': 'off-1',
            'shift_name': 'Shift Malam',
            'shift_date': '2026-06-05',
            'starts_at': '2026-06-05T15:00:00Z',
            'ends_at': '2026-06-05T23:00:00Z',
            // Swapped shifts are excluded from scheduled denominator.
            'status': 'swapped',
            'created_at': '2026-05-25T00:00:00Z',
            'profiles': <String, dynamic>{'full_name': 'Andi'},
          },
        ];

        remote.checkins = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'c-1',
            'client_event_id': 'e-1',
            'site_id': 'site-1',
            'checkpoint_id': 'cp-1',
            'schedule_id': 's-1',
            'officer_id': 'off-1',
            'qr_token_version_scanned': 1,
            'photo_path': 'site-1/checkins/off-1/e-1.jpg',
            'photo_sha256': 'a' * 64,
            'captured_at_client': '2026-06-01T16:00:00Z',
            'synced_at_server': '2026-06-01T16:00:05Z',
            'latitude': -7.2575,
            'longitude': 112.7521,
            'accuracy_m': 10.0,
            'distance_m': 5.0,
            'is_mocked': false,
            'is_offline_submission': false,
            'officer_note': '',
            'auto_status': 'auto_verified',
            'flag_reasons': <String>[],
            'effective_status': 'auto_verified',
            'created_at': '2026-06-01T16:00:05Z',
            'checkpoints': <String, dynamic>{'code': 'POS-01', 'name': 'Gerbang'},
            'officer': <String, dynamic>{'full_name': 'Andi'},
          },
          <String, dynamic>{
            'id': 'c-2',
            'client_event_id': 'e-2',
            'site_id': 'site-1',
            'checkpoint_id': 'cp-1',
            'schedule_id': 's-2',
            'officer_id': 'off-2',
            'qr_token_version_scanned': 1,
            'photo_path': 'site-1/checkins/off-2/e-2.jpg',
            'photo_sha256': 'b' * 64,
            'captured_at_client': '2026-06-02T16:00:00Z',
            'synced_at_server': '2026-06-02T16:00:05Z',
            'latitude': -7.2570,
            'longitude': 112.7521,
            'accuracy_m': 42.0,
            'distance_m': 40.0,
            'is_mocked': false,
            'is_offline_submission': false,
            'officer_note': 'Hujan deras',
            'auto_status': 'flagged_review',
            'flag_reasons': <String>['LOW_GPS_ACCURACY'],
            'manual_status': 'manual_approved',
            'effective_status': 'manual_approved',
            'created_at': '2026-06-02T16:00:05Z',
            'checkpoints': <String, dynamic>{'code': 'POS-01', 'name': 'Gerbang'},
            'officer': <String, dynamic>{'full_name': 'Budi'},
          },
          <String, dynamic>{
            'id': 'c-3',
            'client_event_id': 'e-3',
            'site_id': 'site-1',
            'checkpoint_id': 'cp-2',
            'schedule_id': 's-2',
            'officer_id': 'off-2',
            'qr_token_version_scanned': 1,
            'photo_path': 'site-1/checkins/off-2/e-3.jpg',
            'photo_sha256': 'c' * 64,
            'captured_at_client': '2026-06-02T17:00:00Z',
            'synced_at_server': '2026-06-02T17:00:05Z',
            'latitude': -7.2575,
            'longitude': 112.7521,
            'accuracy_m': 40.0,
            'distance_m': 8.0,
            'is_mocked': false,
            'is_offline_submission': false,
            'officer_note': '',
            'auto_status': 'flagged_review',
            'flag_reasons': <String>['OUTSIDE_SHIFT_WINDOW'],
            'effective_status': 'flagged_review',
            'created_at': '2026-06-02T17:00:05Z',
            'checkpoints': <String, dynamic>{'code': 'POS-02', 'name': 'Taman'},
            'officer': <String, dynamic>{'full_name': 'Budi'},
          },
          <String, dynamic>{
            'id': 'c-4',
            'client_event_id': 'e-4',
            'site_id': 'site-1',
            'checkpoint_id': 'cp-2',
            'schedule_id': 's-4',
            'officer_id': 'off-1',
            'qr_token_version_scanned': 1,
            'photo_path': 'site-1/checkins/off-1/e-4.jpg',
            'photo_sha256': 'd' * 64,
            'captured_at_client': '2026-06-04T16:00:00Z',
            'synced_at_server': '2026-06-04T16:00:05Z',
            'latitude': -7.2575,
            'longitude': 112.7521,
            'accuracy_m': 10.0,
            'distance_m': 5.0,
            'is_mocked': false,
            'is_offline_submission': false,
            'officer_note': '',
            'auto_status': 'auto_verified',
            'flag_reasons': <String>[],
            'manual_status': 'manual_rejected',
            'effective_status': 'manual_rejected',
            'created_at': '2026-06-04T16:00:05Z',
            'checkpoints': <String, dynamic>{'code': 'POS-02', 'name': 'Taman'},
            'officer': <String, dynamic>{'full_name': 'Andi'},
          },
        ];

        remote.reports = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r-1',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'category': 'lampu_mati',
            'title': 'Lampu mati',
            'description': 'Padam di Blok A',
            'photo_path': 'site-1/incidents/res-1/r1.jpg',
            'latitude': -7.25,
            'longitude': 112.75,
            'status': 'open',
            'created_at': '2026-06-05T10:00:00Z',
            'updated_at': '2026-06-05T10:00:00Z',
          },
          <String, dynamic>{
            'id': 'r-2',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'category': 'kerusakan_fasilitas',
            'title': 'Portal macet',
            'description': 'Sudah diperbaiki',
            'photo_path': 'site-1/incidents/res-1/r2.jpg',
            'latitude': -7.25,
            'longitude': 112.75,
            'status': 'resolved',
            'handled_by': 'off-1',
            'created_at': '2026-06-06T10:00:00Z',
            'updated_at': '2026-06-06T12:00:00Z',
          },
          <String, dynamic>{
            'id': 'r-3',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'category': 'lainnya',
            'title': 'Duplikat',
            'description': 'Laporan duplikat',
            'photo_path': 'site-1/incidents/res-1/r3.jpg',
            'latitude': -7.25,
            'longitude': 112.75,
            'status': 'rejected',
            'created_at': '2026-06-06T11:00:00Z',
            'updated_at': '2026-06-06T12:00:00Z',
          },
        ];

        remote.profiles = <Map<String, dynamic>>[
          <String, dynamic>{'id': 'res-1', 'full_name': 'Warga Rina'},
          <String, dynamic>{'id': 'off-1', 'full_name': 'Andi'},
        ];

        // Response durations: 30s, 90s, 210s -> median = 90s, average = 110s.
        // Cancelled false alarm (15s) must not skew response time SLA.
        remote.sosEvents = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'sos-1',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'responder_id': 'off-1',
            'category': 'darurat',
            'latitude': -7.25,
            'longitude': 112.75,
            'address_note': '',
            'note': '',
            'status': 'resolved',
            'triggered_at': '2026-06-05T20:00:00Z',
            'acknowledged_at': '2026-06-05T20:00:30Z',
          },
          <String, dynamic>{
            'id': 'sos-2',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'responder_id': 'off-1',
            'category': 'pencurian',
            'latitude': -7.25,
            'longitude': 112.75,
            'address_note': '',
            'note': '',
            'status': 'resolved',
            'triggered_at': '2026-06-06T20:00:00Z',
            'acknowledged_at': '2026-06-06T20:03:30Z',
          },
          <String, dynamic>{
            'id': 'sos-3',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'responder_id': 'off-1',
            'category': 'medis',
            'latitude': -7.25,
            'longitude': 112.75,
            'address_note': '',
            'note': '',
            'status': 'acknowledged',
            'triggered_at': '2026-06-07T20:00:00Z',
            'acknowledged_at': '2026-06-07T20:01:30Z',
          },
          <String, dynamic>{
            'id': 'sos-4',
            'site_id': 'site-1',
            'reporter_id': 'res-1',
            'category': 'darurat',
            'latitude': -7.25,
            'longitude': 112.75,
            'address_note': '',
            'note': '',
            'status': 'cancelled_false_alarm',
            'triggered_at': '2026-06-08T20:00:00Z',
            'acknowledged_at': '2026-06-08T20:00:15Z',
            'cancel_reason': 'Tertekan tidak sengaja',
          },
        ];

        final summary = await repo.fetchMonthlySummary(
          siteId: 'site-1',
          year: 2026,
          month: 6,
        );

        expect(summary.totalScheduledShifts, 4);
        expect(summary.completedShifts, 2);
        expect(summary.shiftCompletionRate, closeTo(0.5, 0.0001));
        expect(summary.totalCheckins, 4);
        expect(summary.verifiedCheckins, 2);
        expect(summary.flaggedCheckins, 1);
        expect(summary.rejectedCheckins, 1);
        expect(summary.manualApprovedOverrides, 1);
        expect(summary.manualRejectedOverrides, 1);
        expect(summary.openIncidentReports, 1);
        expect(summary.resolvedIncidentReports, 1);
        expect(summary.totalSosEvents, 4);
        expect(summary.medianSosResponseSeconds, closeTo(90.0, 0.001));
        expect(summary.averageSosResponseSeconds, closeTo(110.0, 0.001));
        expect(
          summary.officerStats.map((o) => o.officerName).toList(),
          ['Andi', 'Budi'],
        );

        final csvExport = await repo.exportCheckinsCsv(
          siteId: 'site-1',
          year: 2026,
          month: 6,
        );
        expect(csvExport.bytes, isNotEmpty);
        expect(utf8.decode(csvExport.bytes), contains('manual_approved'));

        final reportCsvExport = await repo.exportIncidentReportsCsv(
          siteId: 'site-1',
          year: 2026,
          month: 6,
        );
        expect(utf8.decode(reportCsvExport.bytes), contains('Warga Rina'));
        expect(utf8.decode(reportCsvExport.bytes), contains('Andi'));

        final sosCsvExport = await repo.exportSosHistoryCsv(
          siteId: 'site-1',
          year: 2026,
          month: 6,
        );
        expect(utf8.decode(sosCsvExport.bytes), contains('Warga Rina'));
        expect(utf8.decode(sosCsvExport.bytes), contains('Tertekan tidak sengaja'));

        remote.fetchCheckinsCalls = 0;
        final pdfExport = await repo.exportMonthlySummaryPdf(
          siteId: 'site-1',
          year: 2026,
          month: 6,
        );
        // Must not duplicate monthly check-ins fetch during PDF export.
        expect(remote.fetchCheckinsCalls, 1);
        expect(
          pdfExport.fileName,
          'laporan_bulanan_perumahan_griya_aman_2026_06.pdf',
        );
        expect(pdfExport.mimeType, 'application/pdf');
        expect(pdfExport.bytes.length, greaterThan(500));
        expect(ascii.decode(pdfExport.bytes.sublist(0, 5)), '%PDF-');
      },
    );

    test('computes even-count SOS median, profile fallback, and December rollover accurately', () async {
      remote.schedules = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 's-1',
          'site_id': 'site-1',
          'officer_id': 'off-x',
          'shift_name': 'Shift Pagi',
          'shift_date': '2026-12-31',
          'starts_at': '2026-12-31T00:00:00Z',
          'ends_at': '2026-12-31T08:00:00Z',
          'status': 'completed',
          'created_at': '2026-12-01T00:00:00Z',
        },
      ];
      remote.profiles = <Map<String, dynamic>>[
        <String, dynamic>{'id': 'off-x', 'full_name': 'Dedi Kurniawan'},
      ];
      // Even count: 40s, 80s -> median = 60s, average = 60s.
      remote.sosEvents = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'sos-a',
          'site_id': 'site-1',
          'reporter_id': 'res-1',
          'category': 'darurat',
          'latitude': -7.25,
          'longitude': 112.75,
          'address_note': '',
          'note': '',
          'status': 'resolved',
          'triggered_at': '2026-12-10T10:00:00Z',
          'acknowledged_at': '2026-12-10T10:00:40Z',
        },
        <String, dynamic>{
          'id': 'sos-b',
          'site_id': 'site-1',
          'reporter_id': 'res-1',
          'category': 'kebakaran',
          'latitude': -7.25,
          'longitude': 112.75,
          'address_note': '',
          'note': '',
          'status': 'resolved',
          'triggered_at': '2026-12-11T10:00:00Z',
          'acknowledged_at': '2026-12-11T10:01:20Z',
        },
        // Unacknowledged SOS should be counted in totalSosEvents, ignored in response SLA.
        <String, dynamic>{
          'id': 'sos-c',
          'site_id': 'site-1',
          'reporter_id': 'res-1',
          'category': 'medis',
          'latitude': -7.25,
          'longitude': 112.75,
          'address_note': '',
          'note': '',
          'status': 'open',
          'triggered_at': '2026-12-12T10:00:00Z',
        },
      ];

      final summary = await repo.fetchMonthlySummary(
        siteId: 'site-1',
        year: 2026,
        month: 12,
      );

      expect(remote.lastStartDate, DateTime.utc(2026, 12, 1));
      expect(remote.lastEndDateInclusive, DateTime.utc(2026, 12, 31));
      expect(remote.lastStartUtc, DateTime.utc(2026, 12, 1));
      expect(remote.lastEndUtcExclusive, DateTime.utc(2027, 1, 1));
      expect(summary.totalSosEvents, 3);
      expect(summary.medianSosResponseSeconds, closeTo(60.0, 0.001));
      expect(summary.averageSosResponseSeconds, closeTo(60.0, 0.001));
      expect(summary.officerStats.single.officerName, 'Dedi Kurniawan');
    });

    test('handles short IDs, non-Latin-1 characters, and duration rounding safely in PDF export', () async {
      expect(PdfReportGenerator.formatDurationSeconds(null), 'N/A');
      expect(PdfReportGenerator.formatDurationSeconds(-5), 'N/A');
      expect(PdfReportGenerator.formatDurationSeconds(double.nan), 'N/A');
      expect(PdfReportGenerator.formatDurationSeconds(45.2), '45 dtk');
      expect(PdfReportGenerator.formatDurationSeconds(59.6), '1 mnt 0 dtk');
      expect(PdfReportGenerator.formatDurationSeconds(119.8), '2 mnt 0 dtk');

      final shortIdCheckin = PatrolCheckin(
        id: 'c1',
        clientEventId: 'e1',
        siteId: 's1',
        checkpointId: 'cp1',
        officerId: 'u1',
        qrTokenVersionScanned: 1,
        photoPath: 's1/checkins/u1/e1.jpg',
        photoSha256: 'a' * 64,
        capturedAtClient: DateTime.utc(2026, 6, 1, 14, 30),
        syncedAtServer: DateTime.utc(2026, 6, 1, 14, 30, 5),
        latitude: -7.25,
        longitude: 112.75,
        accuracyMeters: 12.0,
        distanceMeters: 4.5,
        isMocked: false,
        isOfflineSubmission: false,
        officerNote: 'Catatan aman',
        autoStatus: AutoVerificationStatus.autoVerified,
        flagReasons: const [],
        effectiveStatus: EffectiveCheckinStatus.autoVerified,
        createdAt: DateTime.utc(2026, 6, 1, 14, 30, 5),
      );

      final summary = SupabaseComplianceRepository.computeMonthlySummary(
        siteId: 's1',
        year: 2026,
        month: 6,
        schedules: const [],
        checkins: [shortIdCheckin],
        reports: const [],
        sosEvents: const [],
      );

      final pdf = await PdfReportGenerator.generateMonthlySummaryPdf(
        siteName: 'Perumahan Griya\u2014Aman \u{1F6E1}',
        summary: summary,
        recentCheckins: [shortIdCheckin],
        generatedAtUtc: DateTime.utc(2026, 6, 30, 12, 0),
      );

      expect(pdf.bytes.length, greaterThan(400));
      expect(ascii.decode(pdf.bytes.sublist(0, 5)), '%PDF-');
    });

    test('SharePlusExportSharer writes temp file bytes and invokes share launcher', () async {
      final tempDir = await Directory.systemTemp.createTemp('ronda_export_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      String? sharedPath;
      String? sharedMime;
      String? sharedFileName;
      String? sharedSubject;

      final sharer = SharePlusExportSharer(
        tempDirectoryProvider: () async => tempDir,
        shareLauncher: ({
          required String filePath,
          required String fileName,
          required String mimeType,
          String? subject,
          String? text,
        }) async {
          sharedPath = filePath;
          sharedFileName = fileName;
          sharedMime = mimeType;
          sharedSubject = subject;
        },
      );

      final exportFile = CsvExporter.exportPatrolCheckinsCsv(
        siteName: 'Perumahan Griya Aman',
        year: 2026,
        month: 6,
        checkins: const [],
      );

      await sharer.shareExportFile(
        exportFile,
        subject: 'Rekap Patroli Juni 2026',
      );

      expect(sharedPath, isNotNull);
      expect(sharedFileName, exportFile.fileName);
      expect(sharedMime, 'text/csv');
      expect(sharedSubject, 'Rekap Patroli Juni 2026');

      final writtenFile = File(sharedPath!);
      expect(await writtenFile.exists(), isTrue);
      expect(await writtenFile.readAsBytes(), equals(exportFile.bytes));
    });

    test('validates period bounds and maps RLS errors to PermissionFailure', () async {
      await expectLater(
        repo.fetchMonthlySummary(siteId: 'site-1', year: 2026, month: 13),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repo.fetchMonthlySummary(siteId: 'site-1', year: 2019, month: 1),
        throwsA(isA<ValidationFailure>()),
      );

      remote.nextError = const PostgrestException(
        message: 'Akses ditolak',
        code: '42501',
      );
      await expectLater(
        repo.exportCheckinsCsv(siteId: 'site-1', year: 2026, month: 6),
        throwsA(isA<PermissionFailure>()),
      );
    });
  });
}
