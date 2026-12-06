import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/checkin/checkin_confirm_sheet.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/permission_disclosure_dialog.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:uuid/uuid.dart';

/// Step 2 of Officer check-in: live camera only (no gallery) with compact JetBrains Mono HUD.
/// Supports regular QR check-in, damaged-QR fallback, and no-QR Empty House inspection.
class ForensicCameraScreen extends ConsumerStatefulWidget {
  const ForensicCameraScreen({
    super.key,
    required this.site,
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
  final String qrRawPayload;
  final bool isQrDamagedBypass;
  final double? qrScannedLat;
  final double? qrScannedLng;
  final DateTime? qrScannedAt;
  final int? qrScannedMonotonicMs;
  final PatrolSchedule? activeSchedule;

  @override
  ConsumerState<ForensicCameraScreen> createState() =>
      _ForensicCameraScreenState();
}

class _ForensicCameraScreenState extends ConsumerState<ForensicCameraScreen> {
  static const Uuid _uuid = Uuid();
  bool _isCapturing = false;
  String? _statusMessage;
  bool _isError = false;

  bool get _isEmptyHouse => widget.emptyHouseWatch != null;
  double get _targetLat =>
      widget.checkpoint?.latitude ?? widget.emptyHouseWatch!.latitude;
  double get _targetLng =>
      widget.checkpoint?.longitude ?? widget.emptyHouseWatch!.longitude;
  int get _targetRadius => widget.checkpoint?.radiusMeters ?? 30;
  String get _targetTitle =>
      widget.checkpoint?.name ?? widget.emptyHouseWatch!.houseLabel;
  String get _targetCode => widget.checkpoint?.code ?? 'RUMAH KOSONG';

  Future<LocationReading> _resolveLocationReading() async {
    final cached = ref.read(liveLocationProvider).asData?.value;
    if (cached != null) return cached;
    return ref.read(locationServiceProvider).getCurrentReading();
  }

  Future<void> _captureLivePhoto() async {
    final accepted = await ensurePermissionDisclosureAccepted(
      context,
      ref,
      kind: PermissionDisclosureKind.cameraAndLocation,
    );
    if (!accepted || !mounted) return;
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
      if (!mounted) return;

      if (processed == null) {
        setState(() {
          _statusMessage =
              'Pengambilan foto dibatalkan. Foto langsung dari kamera wajib diambil untuk melanjutkan.';
          _isError = false;
        });
        return;
      }

      final location = await _resolveLocationReading();
      if (!mounted) return;

      setState(() => _isCapturing = false);
      final outcome = await showModalBottomSheet<CheckinSubmitOutcome>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => CheckinConfirmSheet(
          site: widget.site, checkpoint: widget.checkpoint, emptyHouseWatch: widget.emptyHouseWatch,
          clientEventId: clientEventId, qrRawPayload: widget.qrRawPayload, isQrDamagedBypass: widget.isQrDamagedBypass,
          qrScannedLat: widget.qrScannedLat, qrScannedLng: widget.qrScannedLng, qrScannedAt: widget.qrScannedAt,
          qrScannedMonotonicMs: widget.qrScannedMonotonicMs, photo: processed, location: location, activeSchedule: widget.activeSchedule,
        ),
      );
      if (!mounted) return;
      if (outcome != null && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(outcome);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = AppFailure.fromException(error).message;
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final reading = ref.watch(liveLocationProvider).asData?.value;
    final isOnline = ref.watch(isOnlineProvider).asData?.value ?? true;

    final distanceMeters = reading == null
        ? null
        : HaversineCalculator.distanceMeters(
            lat1: reading.latitude,
            lng1: reading.longitude,
            lat2: _targetLat,
            lng2: _targetLng,
          );
    final qrElapsedSeconds = widget.qrScannedAt == null
        ? null
        : DateTime.now()
              .toUtc()
              .difference(widget.qrScannedAt!.toUtc())
              .inSeconds
              .abs();
    final qrDriftMeters =
        (reading != null &&
            widget.qrScannedLat != null &&
            widget.qrScannedLng != null)
        ? HaversineCalculator.distanceMeters(
            lat1: widget.qrScannedLat!,
            lng1: widget.qrScannedLng!,
            lat2: reading.latitude,
            lng2: reading.longitude,
          )
        : null;

    final modeBadge = _isEmptyHouse
        ? const StatusBadge.custom(
            label: 'Pemeriksaan Rumah Kosong (Tanpa QR)',
            icon: Icons.home_work_outlined,
            tone: StatusTone.flagged,
            compact: true,
          )
        : (widget.isQrDamagedBypass
              ? const StatusBadge.custom(
                  label: 'Stiker QR Rusak · Wajib Foto Kondisi Pos',
                  icon: Icons.warning_amber_rounded,
                  tone: StatusTone.flagged,
                  compact: true,
                )
              : const StatusBadge.custom(
                  label: 'QR Terpindai · Wajib Foto Kamera Langsung',
                  icon: Icons.verified_outlined,
                  tone: StatusTone.verified,
                  compact: true,
                ));

    return Scaffold(
      appBar: AppBar(title: Text('Foto Bukti $_targetCode')),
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
                    _isEmptyHouse
                        ? 'Pemeriksaan Rumah Kosong: Foto Langsung'
                        : 'Langkah 2 dari 3: Foto Langsung Kamera',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.accentOperational,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  ForensicStrip(
                    title: 'HUD Kamera Forensik (Dual-GPS)',
                    entries: [
                      ForensicEntry(
                        label: 'GPS Kamera',
                        value: reading != null
                            ? '${reading.accuracyMeters.toStringAsFixed(0)} m'
                            : 'Menunggu',
                        icon: Icons.gps_fixed_outlined,
                        isAlert:
                            reading != null && reading.accuracyMeters > 35.0,
                      ),
                      ForensicEntry(
                        label: 'Jarak ke Titik',
                        value: distanceMeters != null
                            ? '${distanceMeters.toStringAsFixed(1)} m'
                            : '-',
                        icon: Icons.straighten_outlined,
                        isAlert:
                            distanceMeters != null &&
                            distanceMeters > _targetRadius,
                      ),
                      if (qrElapsedSeconds != null &&
                          !widget.isQrDamagedBypass &&
                          !_isEmptyHouse)
                        ForensicEntry(
                          label: 'QR ke Foto',
                          value:
                              '${qrElapsedSeconds}s${qrDriftMeters != null ? ' · ${qrDriftMeters.toStringAsFixed(1)} m' : ''}',
                          icon: Icons.timer_outlined,
                          isAlert:
                              qrElapsedSeconds > 120 ||
                              (qrDriftMeters != null && qrDriftMeters > 30.0),
                        ),
                      ForensicEntry(
                        label: 'Jaringan',
                        value: isOnline ? 'Online' : 'Tanpa Sinyal',
                        icon: isOnline
                            ? Icons.cloud_done_outlined
                            : Icons.cloud_off_outlined,
                      ),
                      if (reading != null && reading.isMocked)
                        const ForensicEntry(
                          label: 'Integritas GPS',
                          value: 'Lokasi Palsu Terdeteksi',
                          icon: Icons.gpp_bad_outlined,
                          isAlert: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: CivicTokens.spaceLg),
                  Material(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                    child: Padding(
                      padding: const EdgeInsets.all(CivicTokens.spaceXl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(_targetTitle, style: textTheme.titleLarge),
                          Text(
                            '$_targetCode · Radius $_targetRadius m',
                            style: tokens.forensicMono.copyWith(
                              color: tokens.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: CivicTokens.spaceMd),
                          Align(alignment: Alignment.centerLeft, child: modeBadge),
                          const SizedBox(height: CivicTokens.spaceMd),
                          Text(
                            'Ambil foto kondisi lokasi secara langsung menggunakan kamera belakang. Impor dari galeri dinonaktifkan untuk menjaga keaslian bukti.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: tokens.inkSecondary,
                            ),
                          ),
                          if (_statusMessage != null) ...[
                            const SizedBox(height: CivicTokens.spaceMd),
                            Material(
                              color: _isError
                                  ? tokens.statusEmergencyTint
                                  : tokens.statusFlaggedTint,
                              borderRadius: BorderRadius.circular(
                                CivicTokens.radiusControl,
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
