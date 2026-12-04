import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/checkin/forensic_camera_screen.dart';
import 'package:ronda_app/presentation/reports/empty_house_checkin_screen.dart';
import 'package:ronda_app/presentation/schedule/schedule_calendar_view.dart';
import 'package:ronda_app/presentation/shared/permission_disclosure_dialog.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

class _CountingPhotoService extends ForensicPhotoService {
  int captureCalls = 0;

  @override
  Future<ProcessedForensicPhoto?> captureLivePhotoAndProcess({
    required String clientEventId,
  }) async {
    captureCalls += 1;
    // Return null so test cleanly observes capture invocation without pushing a confirm sheet.
    return null;
  }
}

Site _site() => Site(
  id: 'site-play',
  name: 'Perumahan Cendana',
  siteType: SiteType.perumahan,
  addressSummary: 'RW 04 Cendana',
  inviteCode: 'PLAY26',
  requireJoinApproval: true,
  centerLat: -6.2003,
  centerLng: 106.8168,
  defaultGeofenceMeters: 30,
  sosEscalationMinutes: 2,
  createdBy: 'admin-1',
  createdAt: DateTime.utc(2026, 4, 1),
);

Checkpoint _checkpoint() => Checkpoint(
  id: 'cp-play-1',
  siteId: 'site-play',
  code: 'POS-01',
  name: 'Gerbang Utama',
  description: 'Pos depan',
  latitude: -6.2003,
  longitude: 106.8168,
  radiusMeters: 30,
  sortOrder: 1,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 4, 1),
);

EmptyHouseWatch _watch() => EmptyHouseWatch(
  id: 'watch-play-1',
  siteId: 'site-play',
  residentId: 'res-1',
  houseLabel: 'Blok C4 No. 12',
  latitude: -6.2003,
  longitude: 106.8168,
  startDate: DateTime.utc(2026, 4, 21),
  endDate: DateTime.utc(2026, 4, 25),
  emergencyContact: '081234567890',
  notes: 'Lampu teras menyala otomatis.',
  status: EmptyHouseStatus.active,
  createdAt: DateTime.utc(2026, 4, 20),
  residentName: 'Warga C4',
);

void main() {
  test(
    'AndroidManifest.xml declares only foreground Play Store permissions and zero forbidden permissions',
    () {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      expect(manifestFile.existsSync(), isTrue);
      final xml = manifestFile.readAsStringSync();

      expect(xml, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
      expect(xml, isNot(contains('READ_MEDIA_IMAGES')));
      expect(xml, isNot(contains('READ_MEDIA_VIDEO')));
      expect(xml, isNot(contains('READ_EXTERNAL_STORAGE')));
      expect(xml, isNot(contains('WRITE_EXTERNAL_STORAGE')));
      expect(xml, isNot(contains('USE_EXACT_ALARM')));
      expect(xml, isNot(contains('RECEIVE_BOOT_COMPLETED')));

      expect(xml, contains('android.permission.CAMERA'));
      expect(xml, contains('android.permission.ACCESS_FINE_LOCATION'));
      expect(xml, contains('android.permission.ACCESS_COARSE_LOCATION'));
      expect(xml, contains('android.permission.POST_NOTIFICATIONS'));
    },
  );

  test(
    'FilePermissionDisclosureStore persists acceptance durably across instances',
    () async {
      final tempDir = Directory.systemTemp.createTempSync('ronda_disclosure_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final storeA = FilePermissionDisclosureStore(
        directoryProvider: () async => tempDir,
      );
      expect(await storeA.hasAccepted(PermissionDisclosureKind.location), isFalse);
      expect(await storeA.hasAccepted(PermissionDisclosureKind.camera), isFalse);
      expect(
        await storeA.hasAccepted(PermissionDisclosureKind.cameraAndLocation),
        isFalse,
      );

      await storeA.markAccepted(PermissionDisclosureKind.cameraAndLocation);

      final storeB = FilePermissionDisclosureStore(
        directoryProvider: () async => tempDir,
      );
      expect(await storeB.hasAccepted(PermissionDisclosureKind.location), isTrue);
      expect(await storeB.hasAccepted(PermissionDisclosureKind.camera), isTrue);
      expect(
        await storeB.hasAccepted(PermissionDisclosureKind.cameraAndLocation),
        isTrue,
      );
    },
  );

  testWidgets(
    'ForensicCameraScreen shows Prominent Disclosure before camera capture in Light Mode and blocks when declined',
    (tester) async {
      final photoService = _CountingPhotoService();
      final disclosureStore = InMemoryPermissionDisclosureStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            permissionDisclosureStoreProvider.overrideWithValue(disclosureStore),
            forensicPhotoServiceProvider.overrideWithValue(photoService),
            liveLocationProvider.overrideWith(
              (ref) => Stream.value(
                LocationReading(
                  latitude: -6.2003,
                  longitude: 106.8168,
                  accuracyMeters: 8.0,
                  isMocked: false,
                  capturedAtUtc: DateTime.now().toUtc(),
                  monotonicMs: 1000,
                ),
              ),
            ),
            isOnlineProvider.overrideWith((ref) => Stream.value(true)),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: ForensicCameraScreen(
              site: _site(),
              checkpoint: _checkpoint(),
              qrRawPayload: 'RD1|site-play|cp-play-1|1|abcd',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First tap opens Prominent Disclosure; declining prevents camera call.
      await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();
      expect(find.byType(PermissionDisclosureDialog), findsOneWidget);
      expect(find.textContaining('tidak pernah melacak'), findsOneWidget);
      expect(
        find.textContaining('hanya ketika aplikasi sedang dibuka'),
        findsOneWidget,
      );

      await tester.tap(find.text('Nanti Saja'));
      await tester.pumpAndSettle();
      expect(photoService.captureCalls, 0);
      expect(
        await disclosureStore.hasAccepted(
          PermissionDisclosureKind.cameraAndLocation,
        ),
        isFalse,
      );

      // Accepting persists consent and immediately proceeds to camera capture.
      await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saya Mengerti & Lanjutkan'));
      await tester.pumpAndSettle();
      expect(photoService.captureCalls, 1);
      expect(
        await disclosureStore.hasAccepted(
          PermissionDisclosureKind.cameraAndLocation,
        ),
        isTrue,
      );

      // Subsequent tap proceeds directly without re-showing the dialog.
      await tester.ensureVisible(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ambil Foto Langsung (Kamera)'));
      await tester.pumpAndSettle();
      expect(find.byType(PermissionDisclosureDialog), findsNothing);
      expect(photoService.captureCalls, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'EmptyHouseCheckinScreen gates capture behind Prominent Disclosure in Dark Mode and ScheduleCalendarView formats 00:00 - 04:59 WIB',
    (tester) async {
      final photoService = _CountingPhotoService();
      final disclosureStore = InMemoryPermissionDisclosureStore();

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            permissionDisclosureStoreProvider.overrideWithValue(disclosureStore),
            forensicPhotoServiceProvider.overrideWithValue(photoService),
            checkinRepositoryProvider.overrideWithValue(
              const UnconfiguredCheckinRepository(),
            ),
            liveLocationProvider.overrideWith(
              (ref) => Stream.value(
                LocationReading(
                  latitude: -6.2003,
                  longitude: 106.8168,
                  accuracyMeters: 6.0,
                  isMocked: false,
                  capturedAtUtc: DateTime.now().toUtc(),
                  monotonicMs: 1200,
                ),
              ),
            ),
            isOnlineProvider.overrideWith((ref) => Stream.value(true)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: EmptyHouseCheckinScreen(site: _site(), watch: _watch()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ambil Foto Pemeriksaan Rumah'));
      await tester.pumpAndSettle();
      expect(find.byType(PermissionDisclosureDialog), findsOneWidget);

      await tester.tap(find.text('Saya Mengerti & Lanjutkan'));
      await tester.pumpAndSettle();
      expect(photoService.captureCalls, 1);

      // Verify ScheduleCalendarView peak night exclusive-to-inclusive WIB range formatting.
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            siteMonthSchedulesProvider(
              const ScheduleMonthKey(siteId: 'site-play', year: 2026, month: 4),
            ).overrideWith((ref) => Stream.value(const <PatrolSchedule>[])),
            siteShiftSwapsProvider('site-play').overrideWith(
              (ref) => Stream.value(const <ShiftSwap>[]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ScheduleCalendarView(
                siteId: 'site-play',
                site: _site(),
                role: SiteRole.resident,
                currentUserId: 'res-1',
                initialDate: DateTime(2026, 4, 21),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('2j Normal / 1j Rawan (00:00 - 04:59 WIB)'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
