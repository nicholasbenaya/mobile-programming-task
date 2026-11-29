import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/repositories/checkpoint_repository.dart';
import 'package:ronda_app/presentation/map/patrol_map_screen.dart';
import 'package:ronda_app/presentation/map/qr_poster_exporter.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

class FakeCheckpointRepository implements CheckpointRepository {
  FakeCheckpointRepository({
    List<Checkpoint>? initialCheckpoints,
    List<CheckpointPatrolSummary>? initialSummary,
  }) : _checkpoints = List<Checkpoint>.from(
         initialCheckpoints ?? const <Checkpoint>[],
       ),
       _summaries = List<CheckpointPatrolSummary>.from(
         initialSummary ?? const <CheckpointPatrolSummary>[],
       );

  final List<Checkpoint> _checkpoints;
  final List<CheckpointPatrolSummary> _summaries;
  final _controller = StreamController<List<Checkpoint>>.broadcast();

  int createCalls = 0;
  int updateCalls = 0;
  int deactivateCalls = 0;
  int regenerateCalls = 0;

  void dispose() {
    _controller.close();
  }

  void _emit() {
    _controller.add(List<Checkpoint>.unmodifiable(_checkpoints));
  }

  @override
  Stream<List<Checkpoint>> watchCheckpoints(
    String siteId, {
    bool activeOnly = false,
  }) async* {
    List<Checkpoint> filter(List<Checkpoint> source) => source
        .where((cp) => cp.siteId == siteId && (!activeOnly || cp.isActive))
        .toList(growable: false);

    yield filter(_checkpoints);
    await for (final snapshot in _controller.stream) {
      yield filter(snapshot);
    }
  }

  @override
  Future<Checkpoint> createCheckpoint({
    required String siteId,
    required String code,
    required String name,
    String description = '',
    required double latitude,
    required double longitude,
    int radiusMeters = 30,
    int sortOrder = 0,
    String? targetTimeLocal,
  }) async {
    createCalls++;
    final cp = Checkpoint(
      id: 'cp-${_checkpoints.length + 1}',
      siteId: siteId,
      code: code.toUpperCase(),
      name: name,
      description: description,
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
      sortOrder: sortOrder,
      targetTimeLocal: targetTimeLocal,
      qrTokenVersion: 1,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    _checkpoints.add(cp);
    _emit();
    return cp;
  }

  @override
  Future<Checkpoint> updateCheckpoint({
    required String checkpointId,
    String? code,
    String? name,
    String? description,
    double? latitude,
    double? longitude,
    int? radiusMeters,
    int? sortOrder,
    String? targetTimeLocal,
    bool clearTargetTimeLocal = false,
    bool? isActive,
  }) async {
    updateCalls++;
    final index = _checkpoints.indexWhere((cp) => cp.id == checkpointId);
    final updated = _checkpoints[index].copyWith(
      code: code,
      name: name,
      description: description,
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
      sortOrder: sortOrder,
      targetTimeLocal: targetTimeLocal,
      clearTargetTimeLocal: clearTargetTimeLocal,
      isActive: isActive,
    );
    _checkpoints[index] = updated;
    _emit();
    return updated;
  }

  @override
  Future<void> deactivateCheckpoint(String checkpointId) async {
    deactivateCalls++;
    await updateCheckpoint(checkpointId: checkpointId, isActive: false);
  }

  @override
  Future<CheckpointQrPayload> getAdminQrPayload(String checkpointId) async {
    final cp = _checkpoints.firstWhere((item) => item.id == checkpointId);
    return CheckpointQrPayload(
      checkpointId: cp.id,
      siteId: cp.siteId,
      code: cp.code,
      name: cp.name,
      qrTokenVersion: cp.qrTokenVersion,
      qrPayload:
          'RD1|${cp.siteId}|${cp.id}|${cp.qrTokenVersion}|${'a' * 64}',
    );
  }

  @override
  Future<CheckpointQrPayload> regenerateQrToken(String checkpointId) async {
    regenerateCalls++;
    final index = _checkpoints.indexWhere((cp) => cp.id == checkpointId);
    final updated = _checkpoints[index].copyWith(
      qrTokenVersion: _checkpoints[index].qrTokenVersion + 1,
    );
    _checkpoints[index] = updated;
    _emit();
    return getAdminQrPayload(checkpointId);
  }

  @override
  Future<List<CheckpointPatrolSummary>> fetchPatrolSummary({
    required String siteId,
    DateTime? since,
  }) async => _summaries;
}

class FakeQrPosterExporter implements QrPosterExporter {
  int pdfShareCalls = 0;
  int pngShareCalls = 0;
  CheckpointQrPayload? lastPdfPayload;

  @override
  Future<void> sharePdfPoster({
    required Site site,
    required Checkpoint checkpoint,
    required CheckpointQrPayload payload,
  }) async {
    pdfShareCalls++;
    lastPdfPayload = payload;
  }

  @override
  Future<void> sharePngPoster({
    required Site site,
    required Checkpoint checkpoint,
    required Uint8List pngBytes,
  }) async {
    pngShareCalls++;
  }
}

Site _sampleSite() => Site(
  id: '11111111-1111-1111-1111-111111111111',
  name: 'Perumahan Taman Surya',
  siteType: SiteType.perumahan,
  addressSummary: 'Surabaya Barat',
  inviteCode: 'SURYA001',
  requireJoinApproval: true,
  centerLat: -7.28251,
  centerLng: 112.79548,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 3,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 1, 1),
);

SiteMembershipWithSite _membershipFor(SiteRole role) => SiteMembershipWithSite(
  membership: SiteMembership(
    id: 'mem-${role.value}',
    siteId: '11111111-1111-1111-1111-111111111111',
    userId: 'user-${role.value}',
    role: role,
    status: MembershipStatus.active,
    unitAddress: 'Blok A No. 1',
    joinedAt: DateTime.utc(2026, 1, 1),
  ),
  site: _sampleSite(),
);

Checkpoint _sampleCheckpoint({
  String id = '22222222-2222-2222-2222-222222222222',
  String code = 'POS-01',
  String name = 'Pos Gerbang Utama',
  double lat = -7.28251,
  double lng = 112.79548,
  bool isActive = true,
  String? targetTimeLocal,
}) => Checkpoint(
  id: id,
  siteId: '11111111-1111-1111-1111-111111111111',
  code: code,
  name: name,
  description: 'Tempel stiker QR di sisi dalam pos jaga.',
  latitude: lat,
  longitude: lng,
  radiusMeters: 30,
  sortOrder: 0,
  targetTimeLocal: targetTimeLocal,
  qrTokenVersion: 1,
  isActive: isActive,
  createdAt: DateTime.utc(2026, 1, 1),
);

void main() {
  Future<void> setViewport(
    WidgetTester tester, {
    required double width,
    required double height,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('Checkpoint visual status & PDF poster bytes', () {
    test('resolveCheckpointVisualStatus classifies all 5 operational states', () {
      final now = DateTime(2026, 11, 29, 22, 15);
      final cpActive = _sampleCheckpoint(targetTimeLocal: '22:30');
      final cpMissed = _sampleCheckpoint(targetTimeLocal: '20:00');
      final cpUpcoming = _sampleCheckpoint(targetTimeLocal: '23:30');
      final cpInactive = _sampleCheckpoint(isActive: false);

      expect(
        resolveCheckpointVisualStatus(
          checkpoint: cpActive,
          summary: CheckpointPatrolSummary(
            checkpointId: cpActive.id,
            verifiedCount: 1,
            lastVerifiedAt: now,
          ),
          now: now,
        ),
        CheckpointVisualStatus.verified,
      );
      expect(
        resolveCheckpointVisualStatus(checkpoint: cpActive, now: now),
        CheckpointVisualStatus.activeWindow,
      );
      expect(
        resolveCheckpointVisualStatus(checkpoint: cpMissed, now: now),
        CheckpointVisualStatus.missed,
      );
      expect(
        resolveCheckpointVisualStatus(checkpoint: cpUpcoming, now: now),
        CheckpointVisualStatus.upcoming,
      );
      expect(
        resolveCheckpointVisualStatus(checkpoint: cpInactive, now: now),
        CheckpointVisualStatus.inactive,
      );
    });

    test('buildCheckpointPosterPdfBytes generates valid PDF bytes', () async {
      final site = _sampleSite();
      final cp = _sampleCheckpoint();
      final payload = CheckpointQrPayload(
        checkpointId: cp.id,
        siteId: site.id,
        code: cp.code,
        name: cp.name,
        qrTokenVersion: 1,
        qrPayload: 'RD1|${site.id}|${cp.id}|1|${'b' * 64}',
      );

      final bytes = await buildCheckpointPosterPdfBytes(
        site: site,
        checkpoint: cp,
        payload: payload,
      );

      expect(bytes.length, greaterThan(500));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('PatrolMapScreen role behavior, Admin CRUD, and Printable QR Poster', () {
    testWidgets(
      'Officer sees live GPS, Haversine distance, and Check-In CTA without Admin controls',
      (tester) async {
        await setViewport(tester, width: 360, height: 780);
        final cp = _sampleCheckpoint();
        final repo = FakeCheckpointRepository(initialCheckpoints: [cp]);
        addTearDown(repo.dispose);
        Checkpoint? startedCheckinFor;

        final reading = LocationReading(
          latitude: -7.28255,
          longitude: 112.79550,
          accuracyMeters: 12.0,
          isMocked: false,
          capturedAtUtc: DateTime.utc(2026, 11, 29, 15, 0),
          monotonicMs: 1000,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              checkpointRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              liveLocationProvider.overrideWith(
                (ref) => Stream<LocationReading?>.value(reading),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: PatrolMapScreen(
                  activeMembership: _membershipFor(SiteRole.officer),
                  onStartOfficerCheckin: (selected) =>
                      startedCheckinFor = selected,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.text('GPS 12 m'), findsOneWidget);
        expect(find.text('Tambah Pos Patroli'), findsNothing);

        await tester.tap(find.text('Pos Gerbang Utama'));
        await tester.pumpAndSettle();

        expect(find.text('Scan QR & Ambil Foto'), findsOneWidget);
        expect(find.text('Cetak / Ekspor Poster QR'), findsNothing);
        expect(find.textContaining('Dalam Radius'), findsOneWidget);

        await tester.tap(find.text('Scan QR & Ambil Foto'));
        await tester.pumpAndSettle();
        expect(startedCheckinFor?.id, cp.id);
      },
    );

    testWidgets(
      'Resident sees read-only transparency progress without Admin or Officer controls',
      (tester) async {
        await setViewport(tester, width: 900, height: 720);
        final cp1 = _sampleCheckpoint();
        final cp2 = _sampleCheckpoint(
          id: '33333333-3333-3333-3333-333333333333',
          code: 'POS-02',
          name: 'Pos Taman Belakang',
          lat: -7.28300,
          lng: 112.79600,
        );
        final repo = FakeCheckpointRepository(
          initialCheckpoints: [cp1, cp2],
          initialSummary: [
            CheckpointPatrolSummary(
              checkpointId: cp1.id,
              verifiedCount: 2,
              lastVerifiedAt: DateTime.utc(2026, 11, 29, 14, 0),
            ),
          ],
        );
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              checkpointRepositoryProvider.overrideWithValue(repo),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              liveLocationProvider.overrideWith(
                (ref) => Stream<LocationReading?>.value(null),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: PatrolMapScreen(
                  activeMembership: _membershipFor(SiteRole.resident),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('1/2 Pos Terverifikasi'), findsOneWidget);
        expect(find.text('Selesai'), findsOneWidget);

        await tester.tap(find.text('Pos Gerbang Utama'));
        await tester.pumpAndSettle();

        expect(find.text('Pusatkan Peta ke Pos'), findsOneWidget);
        expect(find.text('Scan QR & Ambil Foto'), findsNothing);
        expect(find.text('Cetak / Ekspor Poster QR'), findsNothing);
      },
    );

    testWidgets(
      'Admin creates checkpoint, exports QR PDF poster, regenerates QR token, and deactivates checkpoint',
      (tester) async {
        await setViewport(tester, width: 412, height: 915);
        final repo = FakeCheckpointRepository();
        final exporter = FakeQrPosterExporter();
        addTearDown(repo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              checkpointRepositoryProvider.overrideWithValue(repo),
              qrPosterExporterProvider.overrideWithValue(exporter),
              mapNetworkTilesEnabledProvider.overrideWithValue(false),
              liveLocationProvider.overrideWith(
                (ref) => Stream<LocationReading?>.value(null),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: PatrolMapScreen(
                  activeMembership: _membershipFor(SiteRole.admin),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Empty state with Admin CTA.
        expect(find.text('Belum ada titik patroli'), findsOneWidget);
        await tester.tap(find.text('Tambah Pos Patroli').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama Pos Patroli'),
          'Pos Gerbang Selatan',
        );
        await tester.ensureVisible(find.text('Simpan Pos Baru'));
        await tester.tap(find.text('Simpan Pos Baru'));
        await tester.pumpAndSettle();

        expect(repo.createCalls, 1);
        expect(find.text('Pos Gerbang Selatan'), findsOneWidget);

        // Open detail sheet and launch Printable QR Poster screen.
        await tester.tap(find.text('Pos Gerbang Selatan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cetak / Ekspor Poster QR'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(find.text('Perumahan Taman Surya'), findsOneWidget);
        expect(find.textContaining('Token v1'), findsOneWidget);

        await tester.ensureVisible(find.text('Ekspor Poster PDF'));
        await tester.tap(find.text('Ekspor Poster PDF'));
        await tester.pumpAndSettle();
        expect(exporter.pdfShareCalls, 1);

        await tester.ensureVisible(find.text('Buat Ulang Token QR'));
        await tester.tap(find.text('Buat Ulang Token QR'));
        await tester.pumpAndSettle();
        expect(find.text('Buat Ulang Token QR?'), findsOneWidget);

        await tester.tap(find.text('Cabut & Buat Baru'));
        await tester.pumpAndSettle();
        expect(repo.regenerateCalls, 1);
        expect(find.textContaining('Token v2'), findsOneWidget);

        // Return to map and deactivate checkpoint.
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Pos Gerbang Selatan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nonaktifkan'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(repo.deactivateCalls, 1);
      },
    );
  });
}
