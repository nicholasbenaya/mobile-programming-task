import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/checkin/checkin_confirm_sheet.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:uuid/uuid.dart';

/// Step 2 of Officer check-in: mandatory live camera capture (no gallery) with live GPS strip.
class ForensicCameraScreen extends ConsumerStatefulWidget {
  const ForensicCameraScreen({
    super.key,
    required this.site,
    required this.checkpoint,
    required this.qrRawPayload,
  });

  final Site site;
  final Checkpoint checkpoint;
  final String qrRawPayload;

  @override
  ConsumerState<ForensicCameraScreen> createState() =>
      _ForensicCameraScreenState();
}

class _ForensicCameraScreenState extends ConsumerState<ForensicCameraScreen> {
  static const Uuid _uuid = Uuid();
  bool _isCapturing = false;
  String? _statusMessage;
  bool _isError = false;

  Future<LocationReading> _resolveLocationReading() async {
    final cached = ref.read(liveLocationProvider).asData?.value;
    if (cached != null) {
      return cached;
    }
    return ref.read(locationServiceProvider).getCurrentReading();
  }

  Future<void> _captureLivePhoto() async {
    setState(() {
      _isCapturing = true;
      _statusMessage = null;
      _isError = false;
    });

    final clientEventId = _uuid.v4();
    try {
      final photoService = ref.read(forensicPhotoServiceProvider);
      final processed = await photoService.captureLivePhotoAndProcess(
        clientEventId: clientEventId,
      );
      if (!mounted) {
        return;
      }

      if (processed == null) {
        setState(() {
          _statusMessage =
              'Pengambilan foto dibatalkan. Foto langsung dari kamera wajib diambil untuk melanjutkan check-in.';
          _isError = false;
        });
        return;
      }

      final location = await _resolveLocationReading();
      if (!mounted) {
        return;
      }

      setState(() => _isCapturing = false);
      await _openConfirmationSheet(
        clientEventId: clientEventId,
        photo: processed,
        location: location,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _statusMessage = AppFailure.fromException(error).message;
        _isError = true;
      });
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<void> _openConfirmationSheet({
    required String clientEventId,
    required ProcessedForensicPhoto photo,
    required LocationReading location,
  }) async {
    final outcome = await showModalBottomSheet<CheckinSubmitOutcome>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CheckinConfirmSheet(
        site: widget.site,
        checkpoint: widget.checkpoint,
        clientEventId: clientEventId,
        qrRawPayload: widget.qrRawPayload,
        photo: photo,
        location: location,
      ),
    );
    if (!mounted) {
      return;
    }

    if (outcome != null) {
      Navigator.of(context).pop(outcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final locationAsync = ref.watch(liveLocationProvider);
    final isOnline = ref.watch(isOnlineProvider).asData?.value ?? true;
    final reading = locationAsync.asData?.value;

    double? distanceMeters;
    if (reading != null) {
      distanceMeters = HaversineCalculator.distanceMeters(
        lat1: reading.latitude,
        lng1: reading.longitude,
        lat2: widget.checkpoint.latitude,
        lng2: widget.checkpoint.longitude,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Foto Bukti ${widget.checkpoint.code}')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Langkah 2 dari 3: Foto Langsung Kamera',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.accentOperational,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  // Live GPS status bar required by DESIGN.md 6.1.
                  ForensicStrip(
                    title: 'Status GPS & Jaringan Langsung',
                    entries: [
                      ForensicEntry(
                        label: 'Akurasi GPS',
                        value: reading != null
                            ? '${reading.accuracyMeters.toStringAsFixed(0)} m'
                            : 'Menunggu kunci',
                        icon: Icons.gps_fixed_outlined,
                        isAlert:
                            reading != null && reading.accuracyMeters > 35.0,
                      ),
                      ForensicEntry(
                        label: 'Jarak ke Pos',
                        value: distanceMeters != null
                            ? '${distanceMeters.toStringAsFixed(1)} m'
                            : '-',
                        icon: Icons.straighten_outlined,
                        isAlert:
                            distanceMeters != null &&
                            distanceMeters > widget.checkpoint.radiusMeters,
                      ),
                      ForensicEntry(
                        label: 'Mode',
                        value: isOnline ? 'Online' : 'Offline (Antrean Lokal)',
                        icon: isOnline
                            ? Icons.cloud_done_outlined
                            : Icons.cloud_off_outlined,
                      ),
                      if (reading != null && reading.isMocked)
                        const ForensicEntry(
                          label: 'Integritas GPS',
                          value: 'Fake GPS Terdeteksi',
                          icon: Icons.gpp_bad_outlined,
                          isAlert: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: CivicTokens.spaceLg),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(CivicTokens.spaceXl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: tokens.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(
                                    CivicTokens.radiusControl,
                                  ),
                                ),
                                child: Icon(
                                  Icons.photo_camera_outlined,
                                  color: tokens.brandPrimary,
                                ),
                              ),
                              const SizedBox(width: CivicTokens.spaceMd),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.checkpoint.name,
                                      style: textTheme.titleLarge,
                                    ),
                                    Text(
                                      '${widget.checkpoint.code} · Radius ${widget.checkpoint.radiusMeters} m',
                                      style: tokens.forensicMono.copyWith(
                                        color: tokens.inkSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: CivicTokens.spaceMd),
                          const StatusBadge.custom(
                            label: 'QR Terpindai · Wajib Foto Kamera Langsung',
                            icon: Icons.verified_outlined,
                            tone: StatusTone.verified,
                            compact: true,
                          ),
                          const SizedBox(height: CivicTokens.spaceMd),
                          Text(
                            'Ambil foto kondisi pos patroli secara langsung menggunakan kamera belakang. Impor dari galeri dinonaktifkan untuk menjaga integritas bukti.',
                            style: textTheme.bodyMedium,
                          ),
                          if (_statusMessage != null) ...[
                            const SizedBox(height: CivicTokens.spaceMd),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: _isError
                                    ? tokens.statusEmergencyTint
                                    : tokens.statusFlaggedTint,
                                borderRadius: BorderRadius.circular(
                                  CivicTokens.radiusControl,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(
                                  CivicTokens.spaceMd,
                                ),
                                child: Text(
                                  _statusMessage!,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: _isError
                                        ? tokens.statusEmergencyText
                                        : tokens.statusFlagged,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: CivicTokens.spaceXl),
                          FilledButton.icon(
                            onPressed: _isCapturing ? null : _captureLivePhoto,
                            icon: _isCapturing
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: tokens.onBrandPrimary,
                                    ),
                                  )
                                : const Icon(Icons.camera_alt_outlined),
                            label: Text(
                              _isCapturing
                                  ? 'Memproses Foto Bukti...'
                                  : 'Ambil Foto Langsung (Kamera)',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
