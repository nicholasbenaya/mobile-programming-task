import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/forensic_photo_service.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/schedule.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/domain/services/qr_codec.dart';
import 'package:ronda_app/presentation/checkin/forensic_camera_screen.dart';
import 'package:ronda_app/presentation/shared/permission_disclosure_dialog.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

typedef QrScannerViewBuilder =
    Widget Function(BuildContext context, ValueChanged<String> onCodeDetected, bool torchEnabled);

/// Step 1 of Officer check-in: QR viewfinder with torch, live GPS-in-radius pill, and damaged-QR fallback.
/// Never renders any QR image or payload on the Officer device.
class QrScanScreen extends ConsumerStatefulWidget {
  const QrScanScreen({super.key, required this.site, required this.checkpoints, this.expectedCheckpoint, this.activeSchedule, this.scannerBuilder});

  final Site site;
  final List<Checkpoint> checkpoints;
  final Checkpoint? expectedCheckpoint;
  final PatrolSchedule? activeSchedule;
  final QrScannerViewBuilder? scannerBuilder;

  @override
  ConsumerState<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends ConsumerState<QrScanScreen> {
  MobileScannerController? _controller;
  bool _scannerAuthorized = false;
  bool _disclosureDeclined = false;
  bool _torchEnabled = false;
  bool _isProcessing = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    if (widget.scannerBuilder != null) {
      _scannerAuthorized = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _initScannerWithDisclosure());
    }
  }

  Future<void> _initScannerWithDisclosure() async {
    if (!mounted) return;
    final ok = await ensurePermissionDisclosureAccepted(
      context,
      ref,
      kind: PermissionDisclosureKind.cameraAndLocation,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _disclosureDeclined = true);
      return;
    }
    setState(() {
      _disclosureDeclined = false;
      _controller ??= MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
      );
      _scannerAuthorized = true;
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    final next = !_torchEnabled;
    if (_controller != null) {
      try {
        await _controller!.toggleTorch();
      } catch (_) {}
    }
    if (mounted) setState(() => _torchEnabled = next);
  }

  ({Checkpoint? checkpoint, double? distanceMeters, bool inRadius}) _resolveNearestTarget(LocationReading? reading) {
    final candidates = widget.expectedCheckpoint != null
        ? <Checkpoint>[widget.expectedCheckpoint!]
        : widget.checkpoints.where((c) => c.isActive).toList(growable: false);
    if (candidates.isEmpty || reading == null) {
      return (checkpoint: widget.expectedCheckpoint, distanceMeters: null, inRadius: false);
    }
    Checkpoint? nearest;
    double? bestDistance;
    for (final cp in candidates) {
      final d = HaversineCalculator.distanceMeters(
        lat1: reading.latitude,
        lng1: reading.longitude,
        lat2: cp.latitude,
        lng2: cp.longitude,
      );
      if (bestDistance == null || d < bestDistance) {
        bestDistance = d;
        nearest = cp;
      }
    }
    final inRadius =
        nearest != null &&
        bestDistance != null &&
        !reading.isMocked &&
        HaversineCalculator.isWithinGeofence(distanceMeters: bestDistance, radiusMeters: nearest.radiusMeters);
    return (checkpoint: nearest, distanceMeters: bestDistance, inRadius: inRadius);
  }

  Future<void> _openCameraStep({
    required Checkpoint checkpoint,
    required String qrRawPayload,
    required bool isQrDamagedBypass,
    LocationReading? qrReading,
  }) async {
    setState(() {
      _isProcessing = true;
      _validationError = null;
    });
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute<CheckinSubmitOutcome>(
        builder: (_) => ForensicCameraScreen(
          site: widget.site, checkpoint: checkpoint, qrRawPayload: qrRawPayload, isQrDamagedBypass: isQrDamagedBypass,
          qrScannedLat: qrReading?.latitude, qrScannedLng: qrReading?.longitude, qrScannedAt: DateTime.now().toUtc(),
          qrScannedMonotonicMs: MonotonicUptimeClock.nowMs(), activeSchedule: widget.activeSchedule,
        ),
      ),
    );
    if (!mounted) return;
    if (outcome != null && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(outcome);
    } else {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _handleDecodedRaw(String rawValue) async {
    if (_isProcessing) return;
    final parsed = QrCodec.tryParse(rawValue);
    if (parsed == null) {
      setState(() => _validationError = 'Format stiker QR tidak dikenali. Pastikan memindai stiker resmi RondaDigital.');
      return;
    }
    if (parsed.siteId != widget.site.id.toLowerCase()) {
      setState(() => _validationError = 'Stiker QR ini terdaftar untuk wilayah lain, bukan ${widget.site.name}.');
      return;
    }
    Checkpoint? matched;
    for (final cp in widget.checkpoints) {
      if (cp.id.toLowerCase() == parsed.checkpointId) {
        matched = cp;
        break;
      }
    }
    if (matched == null || !matched.isActive) {
      setState(() => _validationError = 'Pos patroli pada stiker QR tidak aktif atau tidak ditemukan.');
      return;
    }
    if (widget.expectedCheckpoint != null && matched.id.toLowerCase() != widget.expectedCheckpoint!.id.toLowerCase()) {
      setState(() => _validationError = 'Stiker QR milik ${matched!.code}, bukan ${widget.expectedCheckpoint!.code}.');
      return;
    }
    if (parsed.tokenVersion != matched.qrTokenVersion) {
      setState(
        () => _validationError =
            'Stiker QR versi v${parsed.tokenVersion} sudah dicabut. Gunakan stiker v${matched!.qrTokenVersion}.',
      );
      return;
    }

    await _openCameraStep(
      checkpoint: matched,
      qrRawPayload: parsed.rawPayload,
      isQrDamagedBypass: false,
      qrReading: ref.read(liveLocationProvider).asData?.value,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final reading = ref.watch(liveLocationProvider).asData?.value;
    final target = _resolveNearestTarget(reading);

    final gpsBadge = target.distanceMeters == null
        ? const StatusBadge.custom(label: 'Menunggu Sinyal GPS', icon: Icons.gps_not_fixed_outlined, tone: StatusTone.offline, compact: true)
        : StatusBadge.custom(
            label: target.inRadius
                ? 'Dalam Radius ${target.checkpoint!.code} (${target.distanceMeters!.toStringAsFixed(0)} m)'
                : 'Luar Radius ${target.checkpoint!.code} (${target.distanceMeters!.toStringAsFixed(0)} m)',
            icon: target.inRadius ? Icons.gps_fixed_rounded : Icons.location_searching_rounded,
            tone: target.inRadius ? StatusTone.verified : StatusTone.flagged,
            compact: true,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.expectedCheckpoint != null ? 'Pindai QR ${widget.expectedCheckpoint!.code}' : 'Pindai Pos Patroli'),
        actions: [
          IconButton(
            tooltip: _torchEnabled ? 'Matikan senter' : 'Nyalakan senter',
            onPressed: _toggleTorch,
            icon: Icon(_torchEnabled ? Icons.flash_on_rounded : Icons.flash_off_rounded, color: _torchEnabled ? tokens.accentOperational : null),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: tokens.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceLg, vertical: CivicTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Langkah 1 dari 3: Pindai Stiker QR', style: textTheme.labelMedium?.copyWith(color: tokens.accentOperational, fontWeight: FontWeight.w700)),
                    const SizedBox(height: CivicTokens.spaceXs),
                    gpsBadge,
                  ],
                ),
              ),
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.scannerBuilder != null)
                    widget.scannerBuilder!(context, _handleDecodedRaw, _torchEnabled)
                  else if (_scannerAuthorized && _controller != null)
                    MobileScanner(
                      controller: _controller,
                      onDetect: (capture) {
                        for (final barcode in capture.barcodes) {
                          final raw = barcode.rawValue;
                          if (raw != null && raw.trim().isNotEmpty) {
                            _handleDecodedRaw(raw);
                            break;
                          }
                        }
                      },
                    )
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(CivicTokens.spaceXl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_user_outlined, size: 40, color: tokens.brandPrimary),
                            const SizedBox(height: CivicTokens.spaceSm),
                            Text(
                              _disclosureDeclined
                                  ? 'Izin kamera & lokasi diperlukan untuk memindai stiker QR pos patroli.'
                                  : 'Menyiapkan kamera pemindai QR...',
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
                            ),
                            if (_disclosureDeclined) ...[
                              const SizedBox(height: CivicTokens.spaceMd),
                              FilledButton(
                                onPressed: _initScannerWithDisclosure,
                                child: const Text('Tinjau Izin Kamera & Lokasi'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 240,
                        height: 240,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
                          border: Border.all(color: tokens.accentFill, width: 3),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_validationError != null)
              ColoredBox(
                color: tokens.statusEmergencyTint,
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceMd),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: tokens.statusEmergencyText),
                      const SizedBox(width: CivicTokens.spaceSm),
                      Expanded(child: Text(_validationError!, style: textTheme.bodySmall?.copyWith(color: tokens.statusEmergencyText))),
                      TextButton(onPressed: () => setState(() => _validationError = null), child: const Text('Tutup')),
                    ],
                  ),
                ),
              ),
            ColoredBox(
              color: tokens.surface,
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: (!_isProcessing && target.inRadius && target.checkpoint != null)
                          ? () => _openCameraStep(checkpoint: target.checkpoint!, qrRawPayload: '', isQrDamagedBypass: true, qrReading: reading)
                          : null,
                      icon: const Icon(Icons.broken_image_outlined),
                      label: const Text('Laporkan Stiker QR Rusak / Hilang'),
                    ),
                    if (!target.inRadius) ...[
                      const SizedBox(height: CivicTokens.spaceXs),
                      Text(
                        'Opsi stiker QR rusak aktif otomatis saat Anda berdiri di dalam radius pos.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
