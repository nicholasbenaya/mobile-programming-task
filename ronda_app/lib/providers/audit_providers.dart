import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Filter presets for Admin Rekap & Audit Check-In screen (`DESIGN.md` 6.2 & `PRD.md` 3.2).
enum AuditFilterPreset {
  flaggedReview('Perlu Tinjauan'),
  autoRejected('Ditolak Otomatis'),
  verified('Terverifikasi'),
  all('Semua');

  const AuditFilterPreset(this.labelId);
  final String labelId;
}

/// Sortable columns for V3 Level-2 Admin Audit Table (`DESIGN.md` Section 11.4 / V3.4).
enum AuditSortColumn {
  flag('Kendala/Flag'),
  time('Waktu'),
  checkpoint('Titik Pos'),
  officer('Petugas');

  const AuditSortColumn(this.labelId);
  final String labelId;
}

/// Deterministically sorts audit check-ins by [column] and direction.
List<PatrolCheckin> sortAuditCheckins(
  List<PatrolCheckin> items, {
  required AuditSortColumn column,
  required bool ascending,
}) {
  int severityRank(PatrolCheckin c) {
    if (c.effectiveStatus.isRejected) return 0;
    if (c.effectiveStatus.needsReview || c.flagReasons.isNotEmpty) return 1;
    return 2;
  }

  final sorted = List<PatrolCheckin>.from(items);
  sorted.sort((a, b) {
    final primary = switch (column) {
      AuditSortColumn.flag => severityRank(a).compareTo(severityRank(b)),
      AuditSortColumn.time => a.capturedAtClient.compareTo(b.capturedAtClient),
      AuditSortColumn.checkpoint => '${a.checkpointCode ?? ''} ${a.targetDisplayLabel}'
          .trim()
          .toLowerCase()
          .compareTo(
            '${b.checkpointCode ?? ''} ${b.targetDisplayLabel}'
                .trim()
                .toLowerCase(),
          ),
      AuditSortColumn.officer => (a.officerName ?? '')
          .toLowerCase()
          .compareTo((b.officerName ?? '').toLowerCase()),
    };
    final ordered = ascending ? primary : -primary;
    if (ordered != 0) return ordered;
    return b.capturedAtClient.compareTo(a.capturedAtClient);
  });
  return sorted;
}

/// Human-friendly flag summary defaulting to `'Tanpa Kendala'` when no integrity flags exist.
String primaryFlagLabelForCheckin(PatrolCheckin checkin) {
  if (checkin.flagReasons.isEmpty) {
    return 'Tanpa Kendala';
  }
  return checkin.flagReasons.map((r) => r.labelId).join(', ');
}

/// Immutable query key for [auditQueueProvider].
class AuditQueryParams {
  const AuditQueryParams({
    required this.siteId,
    this.preset = AuditFilterPreset.flaggedReview,
    this.officerId,
    this.checkpointId,
    this.date,
  });

  final String siteId;
  final AuditFilterPreset preset;
  final String? officerId;
  final String? checkpointId;
  final DateTime? date;

  AuditQueueFilter toFilter() {
    final effectiveStatuses = switch (preset) {
      AuditFilterPreset.flaggedReview => const <EffectiveCheckinStatus>[
        EffectiveCheckinStatus.flaggedReview,
      ],
      AuditFilterPreset.autoRejected => const <EffectiveCheckinStatus>[
        EffectiveCheckinStatus.autoRejected,
      ],
      AuditFilterPreset.verified => const <EffectiveCheckinStatus>[
        EffectiveCheckinStatus.autoVerified,
        EffectiveCheckinStatus.manualApproved,
      ],
      AuditFilterPreset.all => null,
    };

    DateTime? fromDate;
    DateTime? toDate;
    if (date != null) {
      // Align filter boundaries to WIB (UTC+7) so midnight patrol shifts match the selected calendar day.
      fromDate = DateTime.utc(
        date!.year,
        date!.month,
        date!.day,
      ).subtract(const Duration(hours: 7));
      toDate = DateTime.utc(
        date!.year,
        date!.month,
        date!.day,
        23,
        59,
        59,
      ).subtract(const Duration(hours: 7));
    }

    return AuditQueueFilter(
      effectiveStatuses: effectiveStatuses,
      officerId: officerId,
      checkpointId: checkpointId,
      fromDate: fromDate,
      toDate: toDate,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuditQueryParams &&
          other.siteId == siteId &&
          other.preset == preset &&
          other.officerId == officerId &&
          other.checkpointId == checkpointId &&
          other.date?.year == date?.year &&
          other.date?.month == date?.month &&
          other.date?.day == date?.day;

  @override
  int get hashCode => Object.hash(
    siteId,
    preset,
    officerId,
    checkpointId,
    date?.year,
    date?.month,
    date?.day,
  );
}

final auditQueueProvider =
    FutureProvider.family<List<PatrolCheckin>, AuditQueryParams>((
      ref,
      params,
    ) {
      return ref
          .watch(checkinRepositoryProvider)
          .fetchAuditQueue(siteId: params.siteId, filter: params.toFilter());
    });

final evidenceSignedUrlProvider = FutureProvider.family<String, String>((
  ref,
  storagePath,
) {
  return ref.watch(checkinRepositoryProvider).getEvidenceSignedUrl(storagePath);
});

final checkinAuditLogsProvider =
    FutureProvider.family<List<CheckinAuditLog>, String>((ref, checkinId) {
      return ref
          .watch(checkinRepositoryProvider)
          .fetchCheckinAuditLogs(checkinId);
    });

class ManualAuditController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<PatrolCheckin> submitReview({
    required String siteId,
    required String checkinId,
    required ManualReviewStatus decision,
    required String reviewNote,
  }) async {
    state = const AsyncLoading();
    try {
      final updated = await ref
          .read(checkinRepositoryProvider)
          .reviewCheckinManual(
            checkinId: checkinId,
            decision: decision,
            reviewNote: reviewNote.trim(),
          );
      ref.invalidate(auditQueueProvider);
      ref.invalidate(checkinAuditLogsProvider(checkinId));
      ref.invalidate(sitePatrolSummaryProvider(siteId));
      state = const AsyncData(null);
      return updated;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}

final manualAuditControllerProvider =
    NotifierProvider<ManualAuditController, AsyncValue<void>>(
      ManualAuditController.new,
    );

OperationalStatus statusBadgeForCheckin(EffectiveCheckinStatus status) {
  return switch (status) {
    EffectiveCheckinStatus.autoVerified => OperationalStatus.autoVerified,
    EffectiveCheckinStatus.manualApproved => OperationalStatus.manualApproved,
    EffectiveCheckinStatus.flaggedReview => OperationalStatus.flaggedReview,
    EffectiveCheckinStatus.autoRejected => OperationalStatus.autoRejected,
    EffectiveCheckinStatus.manualRejected => OperationalStatus.manualRejected,
  };
}

String formatForensicWibDateTime(DateTime utcTime) {
  final wib = utcTime.toUtc().add(const Duration(hours: 7));
  final dd = wib.day.toString().padLeft(2, '0');
  final mm = wib.month.toString().padLeft(2, '0');
  final yyyy = wib.year.toString();
  final hh = wib.hour.toString().padLeft(2, '0');
  final min = wib.minute.toString().padLeft(2, '0');
  final ss = wib.second.toString().padLeft(2, '0');
  return '$dd/$mm/$yyyy $hh:$min:$ss WIB';
}

extension AuditActionLabels on AuditAction {
  String get labelId => switch (this) {
    AuditAction.autoEvaluated => 'Evaluasi Otomatis',
    AuditAction.manualApproved => 'Disetujui Manual',
    AuditAction.manualRejected => 'Ditolak Manual',
  };
}

/// Builds the full monospaced forensic metadata rows displayed in Admin Evidence Inspection.
List<ForensicEntry> buildForensicEntriesForCheckin(PatrolCheckin checkin) {
  final hasDualGps =
      checkin.qrToPhotoDistanceMeters != null ||
      checkin.qrToPhotoSeconds != null ||
      (checkin.qrScannedLat != null && checkin.qrScannedLng != null);
  final driftDist = checkin.qrToPhotoDistanceMeters;
  final driftSec = checkin.qrToPhotoSeconds;
  final driftAlert =
      (driftDist != null && driftDist > 30.0) ||
      (driftSec != null && driftSec > 120);

  return <ForensicEntry>[
    ForensicEntry(
      label: 'Waktu Foto (Perangkat)',
      value: formatForensicWibDateTime(checkin.capturedAtClient),
    ),
    ForensicEntry(
      label: 'Waktu Diterima (Server)',
      value: formatForensicWibDateTime(checkin.syncedAtServer),
    ),
    ForensicEntry(
      label: 'Koordinat Kamera',
      value: ForensicStrip.formatCoordinates(checkin.latitude, checkin.longitude),
    ),
    ForensicEntry(
      label: 'Jarak ke Pos',
      value: '${checkin.distanceMeters.toStringAsFixed(1)} m',
    ),
    ForensicEntry(
      label: 'Akurasi GPS',
      value: '${checkin.accuracyMeters.toStringAsFixed(1)} m',
      isAlert: checkin.accuracyMeters > 35.0,
    ),
    ForensicEntry(
      label: 'Verifikasi QR',
      value: checkin.isEmptyHouseCheckin
          ? 'Rumah Kosong (Foto Langsung)'
          : (checkin.isQrDamagedBypass
                ? 'Stiker QR Rusak (Foto Langsung)'
                : 'Stiker QR v${checkin.qrTokenVersionScanned}'),
      isAlert: checkin.isQrDamagedBypass,
    ),
    if (hasDualGps)
      ForensicEntry(
        label: 'Pergeseran QR ke Foto',
        value:
            '${driftDist != null ? '${driftDist.toStringAsFixed(1)} m' : '-'} · ${driftSec != null ? '$driftSec dtk' : '-'}',
        isAlert: driftAlert,
      ),
    if (checkin.exifCapturedAt != null || checkin.exifLat != null)
      ForensicEntry(
        label: 'Metadata EXIF Kamera',
        value: [
          if (checkin.exifCapturedAt != null)
            formatForensicWibDateTime(checkin.exifCapturedAt!),
          if (checkin.exifLat != null && checkin.exifLng != null)
            ForensicStrip.formatCoordinates(checkin.exifLat!, checkin.exifLng!),
        ].join(' · '),
      ),
    ForensicEntry(
      label: 'Deteksi Fake GPS',
      value: checkin.isMocked ? 'Terdeteksi Mock' : 'GPS Asli',
      isAlert: checkin.isMocked,
    ),
    ForensicEntry(
      label: 'Mode Pengiriman',
      value: checkin.isOfflineSubmission ? 'Tanpa Sinyal (Antrean)' : 'Langsung',
    ),
    ForensicEntry(
      label: 'Integritas Foto (SHA-256)',
      value: checkin.photoSha256,
    ),
  ];
}
