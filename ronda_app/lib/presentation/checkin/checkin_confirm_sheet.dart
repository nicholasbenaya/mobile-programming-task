import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/auto_verification_engine.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/domain/services/patrol_round_engine.dart';
import 'package:ronda_app/presentation/home/officer_shift_status_card.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/auth_site_providers.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';

/// Step 3 of Officer check-in: photo preview, V3 Dual-GPS/EXIF metadata, verdict, and submit CTA.
class CheckinConfirmSheet extends ConsumerStatefulWidget {
  const CheckinConfirmSheet({
    super.key,
    required this.site,
    required this.clientEventId,
    required this.photo,
    required this.location,
    this.checkpoint,
    this.emptyHouseWatch,
    this.qrRawPayload = '',
    this.isQrDamagedBypass = false,
    this.qrScannedLat,
    this.qrScannedLng,
    this.qrScannedAt,
    this.qrScannedMonotonicMs,
    this.activeSchedule,
  }) : assert(checkpoint != null || emptyHouseWatch != null, 'Either checkpoint or emptyHouseWatch must be provided.');

  final Site site;
  final Checkpoint? checkpoint;
  final EmptyHouseWatch? emptyHouseWatch;
  final String clientEventId;
  final String qrRawPayload;
  final bool isQrDamagedBypass;
  final double? qrScannedLat;
  final double? qrScannedLng;
  final DateTime? qrScannedAt;
  final int? qrScannedMonotonicMs;
  final ProcessedForensicPhoto photo;
  final LocationReading location;
  final PatrolSchedule? activeSchedule;

  @override
  ConsumerState<CheckinConfirmSheet> createState() => _CheckinConfirmSheetState();
}

class _CheckinConfirmSheetState extends ConsumerState<CheckinConfirmSheet> {
  final _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  double? get _qrDriftMeters => (widget.qrScannedLat != null && widget.qrScannedLng != null)
      ? HaversineCalculator.distanceMeters(
          lat1: widget.qrScannedLat!,
          lng1: widget.qrScannedLng!,
          lat2: widget.location.latitude,
          lng2: widget.location.longitude,
        )
      : null;

  int? get _qrElapsedSeconds => widget.qrScannedAt == null
      ? null
      : widget.photo.capturedAtUtc.toUtc().difference(widget.qrScannedAt!.toUtc()).inSeconds.abs();

  AutoVerificationResult _evaluatePreview({required bool isOnline}) => AutoVerificationEngine.evaluate(
    AutoVerificationInput(
      checkpoint: widget.checkpoint,
      emptyHouseWatch: widget.emptyHouseWatch,
      qrRawPayload: widget.qrRawPayload,
      isQrDamagedBypass: widget.isQrDamagedBypass,
      qrScannedLat: widget.qrScannedLat,
      qrScannedLng: widget.qrScannedLng,
      qrScannedAt: widget.qrScannedAt,
      qrToPhotoDistanceMeters: _qrDriftMeters,
      qrToPhotoSeconds: _qrElapsedSeconds,
      exifCapturedAt: widget.photo.exifCapturedAt,
      exifLat: widget.photo.exifLat,
      exifLng: widget.photo.exifLng,
      latitude: widget.location.latitude,
      longitude: widget.location.longitude,
      accuracyMeters: widget.location.accuracyMeters,
      isMocked: widget.location.isMocked,
      photoSha256: widget.photo.sha256Hex,
      capturedAtClient: widget.photo.capturedAtUtc,
      evaluatedAtServer: widget.photo.capturedAtUtc,
      isOfflineSubmission: !isOnline,
      activeSchedule: widget.activeSchedule,
    ),
  );

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    var effectiveSchedule = widget.activeSchedule;
    final activeMembership = ref.read(activeMembershipProvider);
    if (activeMembership?.membership.role == SiteRole.officer) {
      final shiftGate = ref.read(officerShiftGateProvider(widget.site.id));
      if (shiftGate.activeShift == null) {
        final msg = officerShiftBlockedMessage(shiftGate);
        setState(() => _errorMessage = msg);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));
        return;
      }
      effectiveSchedule = shiftGate.activeShift;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    final draft = CheckinSubmissionDraft(
      clientEventId: widget.clientEventId,
      siteId: widget.site.id,
      checkpointId: widget.checkpoint?.id ?? '',
      emptyHouseWatchId: widget.emptyHouseWatch?.id,
      scheduleId: effectiveSchedule?.id,
      qrRawPayload: widget.qrRawPayload,
      isQrDamagedBypass: widget.isQrDamagedBypass,
      qrScannedLat: widget.qrScannedLat,
      qrScannedLng: widget.qrScannedLng,
      qrScannedAt: widget.qrScannedAt,
      qrScannedMonotonicMs: widget.qrScannedMonotonicMs,
      qrToPhotoDistanceMeters: _qrDriftMeters,
      qrToPhotoSeconds: _qrElapsedSeconds,
      exifCapturedAt: widget.photo.exifCapturedAt,
      exifLat: widget.photo.exifLat,
      exifLng: widget.photo.exifLng,
      localPhotoPath: widget.photo.localFilePath,
      photoSha256: widget.photo.sha256Hex,
      capturedAtClient: widget.photo.capturedAtUtc,
      monotonicMs: widget.photo.monotonicMs,
      latitude: widget.location.latitude,
      longitude: widget.location.longitude,
      accuracyMeters: widget.location.accuracyMeters,
      isMocked: widget.location.isMocked,
      officerNote: _noteController.text.trim(),
    );

    try {
      final outcome = await ref.read(checkinActionControllerProvider.notifier).submitCheckin(draft);
      if (mounted) Navigator.of(context).pop(outcome);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = AppFailure.fromException(error).message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isOnline = ref.watch(isOnlineProvider).asData?.value ?? true;
    final activeMembership = ref.watch(activeMembershipProvider);
    if (activeMembership?.membership.role == SiteRole.officer) {
      ref.watch(officerShiftGateProvider(widget.site.id));
    }
    final preview = _evaluatePreview(isOnline: isOnline);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final roundNote = formatOfflineRoundAssignment(widget.photo.capturedAtUtc, config: PatrolRoundConfig.fromSite(widget.site));
    final titleLabel = widget.checkpoint != null
        ? '${widget.checkpoint!.code} · ${widget.checkpoint!.name}'
        : 'Rumah Kosong · ${widget.emptyHouseWatch!.houseLabel}';

    final verdictBadge = switch (preview.autoStatus) {
      AutoVerificationStatus.autoVerified => const StatusBadge(status: OperationalStatus.autoVerified, labelOverride: 'Siap Terverifikasi'),
      AutoVerificationStatus.flaggedReview => const StatusBadge(status: OperationalStatus.flaggedReview, labelOverride: 'Akan Ditandai untuk Tinjauan Pengurus'),
      AutoVerificationStatus.autoRejected => const StatusBadge(status: OperationalStatus.autoRejected, labelOverride: 'Berpotensi Ditolak Otomatis'),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(CivicTokens.spaceLg, CivicTokens.spaceLg, CivicTokens.spaceLg, CivicTokens.spaceSection + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Langkah 3 dari 3: Konfirmasi Pemeriksaan', style: textTheme.labelMedium?.copyWith(color: tokens.accentOperational, fontWeight: FontWeight.w700)),
                      Text(titleLabel, style: textTheme.titleLarge),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Batal dan ambil ulang foto',
                  onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            ClipRRect(
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
              child: SizedBox(
                height: 164,
                child: ColoredBox(
                  color: tokens.surfaceSubtle,
                  child: Image.file(
                    File(widget.photo.localFilePath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.photo_camera_back_outlined, size: 32, color: tokens.inkSecondary),
                          const SizedBox(height: 6),
                          Text('Foto bukti tersimpan (${(widget.photo.sizeBytes / 1024).toStringAsFixed(0)} KB)', style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              children: [
                verdictBadge,
                if (!isOnline)
                  const StatusBadge(status: OperationalStatus.offlinePending, labelOverride: 'Tanpa Sinyal: Simpan ke Antrean'),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              isOnline ? roundNote : '$roundNote. Saat jaringan kembali, laporan tetap dihitung pada ronde saat foto diambil.',
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
            if (preview.flagReasons.isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              for (final reason in preview.flagReasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '- ${reason.labelId}',
                    style: textTheme.bodySmall?.copyWith(color: reason.isHardFail ? tokens.statusEmergencyText : tokens.statusFlagged),
                  ),
                ),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            ForensicStrip.metadata(
              title: 'Ringkasan Bukti Kamera',
              latitude: widget.location.latitude,
              longitude: widget.location.longitude,
              timestampLabel: formatForensicWibTime(widget.photo.capturedAtUtc),
              distanceMeters: preview.distanceMeters,
              accuracyMeters: widget.location.accuracyMeters,
              isMocked: widget.location.isMocked,
              sha256Hash: widget.photo.sha256Hex,
              layout: ForensicStripLayout.wrap,
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            TextField(
              controller: _noteController,
              enabled: !_isSubmitting,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: widget.isQrDamagedBypass ? 'Keterangan Kondisi Stiker QR' : 'Catatan Lapangan (Opsional)',
                hintText: widget.isQrDamagedBypass
                    ? 'Contoh: Stiker QR sobek kena hujan, posisi pos aman'
                    : 'Contoh: Pintu gerbang terkunci, lampu pos menyala',
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              Material(
                color: tokens.statusEmergencyTint,
                borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Text(_errorMessage!, style: textTheme.bodyMedium?.copyWith(color: tokens.statusEmergencyText)),
                ),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceXl),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: tokens.onBrandPrimary))
                  : const Icon(Icons.send_rounded),
              label: Text(isOnline ? 'Kirim Check-In' : 'Simpan ke Antrean Tanpa Sinyal'),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton(
              onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
              child: const Text('Ambil Ulang Foto'),
            ),
          ],
        ),
      ),
    );
  }
}
