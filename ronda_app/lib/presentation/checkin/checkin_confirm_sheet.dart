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
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/auto_verification_engine.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';

/// Step 3 of Officer check-in: photo preview, forensic metadata strip, pre-check verdict, and submit CTA.
class CheckinConfirmSheet extends ConsumerStatefulWidget {
  const CheckinConfirmSheet({
    super.key,
    required this.site,
    required this.checkpoint,
    required this.clientEventId,
    required this.qrRawPayload,
    required this.photo,
    required this.location,
    this.activeSchedule,
  });

  final Site site;
  final Checkpoint checkpoint;
  final String clientEventId;
  final String qrRawPayload;
  final ProcessedForensicPhoto photo;
  final LocationReading location;
  final PatrolSchedule? activeSchedule;

  @override
  ConsumerState<CheckinConfirmSheet> createState() =>
      _CheckinConfirmSheetState();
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

  AutoVerificationResult _evaluatePreview({required bool isOnline}) {
    final schedule =
        widget.activeSchedule ??
        PatrolSchedule(
          id: 'preview-window',
          siteId: widget.site.id,
          officerId: 'preview-officer',
          shiftName: 'Shift Aktif',
          shiftDate: widget.photo.capturedAtUtc,
          startsAt: widget.photo.capturedAtUtc.subtract(
            const Duration(hours: 1),
          ),
          endsAt: widget.photo.capturedAtUtc.add(const Duration(hours: 1)),
          status: ScheduleStatus.scheduled,
          createdAt: widget.photo.capturedAtUtc,
        );

    return AutoVerificationEngine.evaluate(
      AutoVerificationInput(
        checkpoint: widget.checkpoint,
        qrRawPayload: widget.qrRawPayload,
        latitude: widget.location.latitude,
        longitude: widget.location.longitude,
        accuracyMeters: widget.location.accuracyMeters,
        isMocked: widget.location.isMocked,
        photoSha256: widget.photo.sha256Hex,
        capturedAtClient: widget.photo.capturedAtUtc,
        evaluatedAtServer: widget.photo.capturedAtUtc,
        isOfflineSubmission: !isOnline,
        activeSchedule: schedule,
      ),
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final draft = CheckinSubmissionDraft(
      clientEventId: widget.clientEventId,
      siteId: widget.site.id,
      checkpointId: widget.checkpoint.id,
      scheduleId: widget.activeSchedule?.id,
      qrRawPayload: widget.qrRawPayload,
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
      final outcome = await ref
          .read(checkinActionControllerProvider.notifier)
          .submitCheckin(draft);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(outcome);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = AppFailure.fromException(error).message;
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isOnline = ref.watch(isOnlineProvider).asData?.value ?? true;
    final preview = _evaluatePreview(isOnline: isOnline);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final verdictBadge = switch (preview.autoStatus) {
      AutoVerificationStatus.autoVerified => const StatusBadge(
        status: OperationalStatus.autoVerified,
        labelOverride: 'Siap Terverifikasi',
      ),
      AutoVerificationStatus.flaggedReview => const StatusBadge(
        status: OperationalStatus.flaggedReview,
        labelOverride: 'Akan Ditandai untuk Tinjauan Admin',
      ),
      AutoVerificationStatus.autoRejected => const StatusBadge(
        status: OperationalStatus.autoRejected,
        labelOverride: 'Berpotensi Ditolak Otomatis',
      ),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceLg,
        CivicTokens.spaceSection + bottomInset,
      ),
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
                      Text(
                        'Langkah 3 dari 3: Konfirmasi Check-In',
                        style: textTheme.labelMedium?.copyWith(
                          color: tokens.accentOperational,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${widget.checkpoint.code} · ${widget.checkpoint.name}',
                        style: textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Batal dan ambil ulang foto',
                  onPressed: _isSubmitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            ClipRRect(
              borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
              child: SizedBox(
                height: 168,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.surfaceSubtle,
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Image.file(
                    File(widget.photo.localFilePath),
                    fit: BoxFit.cover,
                    errorBuilder: (context, _, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.photo_camera_back_outlined,
                            size: 32,
                            color: tokens.inkSecondary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Foto bukti tersimpan lokal (${(widget.photo.sizeBytes / 1024).toStringAsFixed(0)} KB)',
                            style: textTheme.bodySmall,
                          ),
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
                  const StatusBadge(
                    status: OperationalStatus.offlinePending,
                    labelOverride: 'Mode Offline: Masuk Antrean Lokal',
                  ),
              ],
            ),
            if (preview.flagReasons.isNotEmpty) ...[
              const SizedBox(height: CivicTokens.spaceSm),
              for (final reason in preview.flagReasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '- ${reason.labelId}',
                    style: textTheme.bodySmall?.copyWith(
                      color: reason.isHardFail
                          ? tokens.statusEmergencyText
                          : tokens.statusFlagged,
                    ),
                  ),
                ),
            ],
            const SizedBox(height: CivicTokens.spaceMd),
            ForensicStrip.metadata(
              title: 'Bukti Forensik Check-In',
              latitude: widget.location.latitude,
              longitude: widget.location.longitude,
              timestampLabel: formatForensicWibTime(
                widget.photo.capturedAtUtc,
              ),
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
              decoration: const InputDecoration(
                labelText: 'Catatan Lapangan (Opsional)',
                hintText: 'Contoh: Pintu gerbang terkunci, lampu pos menyala',
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: CivicTokens.spaceMd),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.statusEmergencyTint,
                  borderRadius: BorderRadius.circular(
                    CivicTokens.radiusControl,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Text(
                    _errorMessage!,
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.statusEmergencyText,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: CivicTokens.spaceXl),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: tokens.onBrandPrimary,
                      ),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                isOnline ? 'Kirim Check-In' : 'Simpan ke Antrean Offline',
              ),
            ),
            const SizedBox(height: CivicTokens.spaceSm),
            OutlinedButton(
              onPressed: _isSubmitting
                  ? null
                  : () => Navigator.of(context).pop(),
              child: const Text('Ambil Ulang Foto'),
            ),
          ],
        ),
      ),
    );
  }
}
