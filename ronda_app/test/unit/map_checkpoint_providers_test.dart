import 'package:flutter_test/flutter_test.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

Checkpoint _checkpoint({
  String id = 'cp-1',
  String code = 'POS-01',
  String name = 'Pos Gerbang Utama',
}) => Checkpoint(
  id: id,
  siteId: 'site-1',
  code: code,
  name: name,
  description: 'Pos pemeriksaan utama',
  latitude: -7.28251,
  longitude: 112.79548,
  radiusMeters: 30,
  sortOrder: 1,
  qrTokenVersion: 1,
  isActive: true,
  createdAt: DateTime.utc(2026, 4, 1),
);

PatrolCheckin _verifiedCheckin({
  required String id,
  required String checkpointId,
  required String officerId,
  required DateTime capturedAtUtc,
}) => PatrolCheckin(
  id: id,
  clientEventId: 'evt-$id',
  siteId: 'site-1',
  checkpointId: checkpointId,
  officerId: officerId,
  qrTokenVersionScanned: 1,
  photoPath: 'site-1/checkins/$officerId/$id.jpg',
  photoSha256: 'a' * 64,
  capturedAtClient: capturedAtUtc,
  syncedAtServer: capturedAtUtc,
  latitude: -7.28251,
  longitude: 112.79548,
  accuracyMeters: 10.0,
  distanceMeters: 4.0,
  isMocked: false,
  isOfflineSubmission: false,
  officerNote: '',
  autoStatus: AutoVerificationStatus.autoVerified,
  flagReasons: const <CheckinFlagReason>[],
  effectiveStatus: EffectiveCheckinStatus.autoVerified,
  createdAt: capturedAtUtc,
);

void main() {
  group('collectiveCheckpointStatusLabel self vs peer distinction', () {
    test('returns Selesai for Officer A (self) and Selesai oleh rekan for Officer B (peer)', () {
      // 01:15 WIB == 18:15 UTC (previous calendar day), inside peak night round 01:00-01:59 WIB.
      final nowUtc = DateTime.utc(2026, 4, 21, 18, 15);
      final cp1 = _checkpoint(id: 'cp-1', code: 'POS-01');
      final cp2 = _checkpoint(id: 'cp-2', code: 'POS-02', name: 'Pos Timur');
      final window = PatrolRoundEngine.resolveWindowForTimestamp(
        timestamp: nowUtc,
      );
      final evaluation = PatrolRoundEngine.evaluateWindow(
        window: window,
        checkpoints: [cp1, cp2],
        checkins: [
          _verifiedCheckin(
            id: 'chk-a',
            checkpointId: 'cp-1',
            officerId: 'officer-a',
            capturedAtUtc: nowUtc.subtract(const Duration(minutes: 5)),
          ),
        ],
        nowUtc: nowUtc,
      );

      expect(evaluation.verifiedCheckpointIds, contains('cp-1'));
      expect(evaluation.isCheckpointVerifiedBy('cp-1', 'officer-a'), isTrue);
      expect(evaluation.isCheckpointVerifiedBy('cp-1', 'officer-b'), isFalse);

      // Officer A scanned cp-1 -> must see 'Selesai' on own device.
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.verified,
          role: SiteRole.officer,
          verifiedInCurrentRound: true,
          verifiedByCurrentUser: evaluation.isCheckpointVerifiedBy(
            'cp-1',
            'officer-a',
          ),
        ),
        'Selesai',
      );

      // Officer B did not scan cp-1 -> must see 'Selesai oleh rekan'.
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.verified,
          role: SiteRole.officer,
          verifiedInCurrentRound: true,
          verifiedByCurrentUser: evaluation.isCheckpointVerifiedBy(
            'cp-1',
            'officer-b',
          ),
        ),
        'Selesai oleh rekan',
      );
    });

    test('always returns Selesai for Admin and Resident regardless of verifiedByCurrentUser', () {
      for (final role in const [SiteRole.admin, SiteRole.resident]) {
        expect(
          collectiveCheckpointStatusLabel(
            CheckpointVisualStatus.verified,
            role: role,
            verifiedInCurrentRound: true,
            verifiedByCurrentUser: false,
          ),
          'Selesai',
        );
        expect(
          collectiveCheckpointStatusLabel(
            CheckpointVisualStatus.verified,
            role: role,
            verifiedInCurrentRound: true,
            verifiedByCurrentUser: true,
          ),
          'Selesai',
        );
      }
    });

    test('handles non-current-round verified and non-verified statuses cleanly', () {
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.verified,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
          verifiedByCurrentUser: false,
        ),
        'Selesai',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.activeWindow,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
        ),
        'Aktif',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.missed,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
        ),
        'Terlewat',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.upcoming,
          role: SiteRole.officer,
          verifiedInCurrentRound: false,
        ),
        'Mendatang',
      );
      expect(
        collectiveCheckpointStatusLabel(
          CheckpointVisualStatus.inactive,
          role: SiteRole.admin,
          verifiedInCurrentRound: false,
        ),
        'Nonaktif',
      );
    });
  });
}
