import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/data/services/location_service.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/report.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/haversine_calculator.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/permission_disclosure_dialog.dart';
import 'package:ronda_app/providers/checkin_providers.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';
import 'package:ronda_app/providers/report_providers.dart';
import 'package:ronda_app/providers/schedule_providers.dart';
import 'package:uuid/uuid.dart';

/// V3 Officer dedicated no-QR live-camera check-in screen for an approved
/// Titip Rumah Kosong temporary patrol priority (strict <= 30 m GPS radius).
class EmptyHouseCheckinScreen extends ConsumerStatefulWidget {
  const EmptyHouseCheckinScreen({
    super.key,
    required this.site,
    required this.watch,
  });

  static const double maxGeofenceMeters = 30.0;

  final Site site;
  final EmptyHouseWatch watch;

  @override
  ConsumerState<EmptyHouseCheckinScreen> createState() =>
      _EmptyHouseCheckinScreenState();
}

class _EmptyHouseCheckinScreenState
    extends ConsumerState<EmptyHouseCheckinScreen> {
  static const Uuid _uuid = Uuid();
  final _noteCtrl = TextEditingController();
  bool _isSubmitting = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<LocationReading> _resolveLocation() async {
    final cached = ref.read(liveLocationProvider).asData?.value;
    return cached ?? ref.read(locationServiceProvider).getCurrentReading();
  }

  Future<void> _captureAndSubmit() async {
    FocusScope.of(context).unfocus();
    final accepted = await ensurePermissionDisclosureAccepted(
      context,
      ref,
      kind: PermissionDisclosureKind.cameraAndLocation,
    );
    if (!accepted || !mounted) return;
    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      final location = await _resolveLocation();
      if (!mounted) return;
      if (location.isMocked) {
        setState(() {
          _statusMessage =
              'Lokasi palsu terdeteksi. Matikan aplikasi lokasi tiruan sebelum memeriksa rumah.';
          _isError = true;
        });
        return;
      }

      final distance = HaversineCalculator.distanceMeters(
        lat1: location.latitude,
        lng1: location.longitude,
        lat2: widget.watch.latitude,
        lng2: widget.watch.longitude,
      );
      if (distance > EmptyHouseCheckinScreen.maxGeofenceMeters) {
        setState(() {
          _statusMessage =
              'Jarak Anda ${distance.toStringAsFixed(0)} m dari rumah. Mendekat hingga dalam radius 30 m untuk mengambil foto pemeriksaan.';
          _isError = true;
        });
        return;
      }

      final clientEventId = _uuid.v4();
      final processed = await ref
          .read(forensicPhotoServiceProvider)
          .captureLivePhotoAndProcess(clientEventId: clientEventId);
      if (!mounted) return;
      if (processed == null) {
        setState(() {
          _statusMessage =
              'Pengambilan foto dibatalkan. Foto langsung dari kamera wajib diambil untuk mencatat pemeriksaan.';
          _isError = false;
        });
        return;
      }

      final draft = CheckinSubmissionDraft(
        clientEventId: clientEventId,
        siteId: widget.site.id,
        checkpointId: '',
        emptyHouseWatchId: widget.watch.id,
        qrRawPayload: '',
        isQrDamagedBypass: false,
        localPhotoPath: processed.localFilePath,
        photoSha256: processed.sha256Hex,
        capturedAtClient: processed.capturedAtUtc,
        monotonicMs: processed.monotonicMs,
        exifCapturedAt: processed.exifCapturedAt,
        exifLat: processed.exifLat,
        exifLng: processed.exifLng,
        latitude: location.latitude,
        longitude: location.longitude,
        accuracyMeters: location.accuracyMeters,
        isMocked: location.isMocked,
        officerNote: _noteCtrl.text.trim(),
      );

      final outcome = await ref
          .read(checkinActionControllerProvider.notifier)
          .submitCheckin(draft);
      ref.invalidate(emptyHouseCheckinsProvider(widget.watch.id));

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(outcome);
      } else {
        setState(() {
          _statusMessage = outcome.isQueuedOffline
              ? 'Foto pemeriksaan disimpan ke antrean offline dan akan dikirim otomatis.'
              : 'Foto pemeriksaan rumah kosong berhasil dikirim ke pemilik rumah.';
          _isError = false;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = AppFailure.fromException(error).message;
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _alertBox(Color bg, Color fg, IconData icon, String msg) => DecoratedBox(
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
    ),
    child: Padding(
      padding: const EdgeInsets.all(CivicTokens.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: CivicTokens.spaceSm),
          Expanded(
            child: Text(
              msg,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final priorityBg = isDark ? const Color(0xFF23183A) : const Color(0xFFF3EEFF);
    final priorityAccent = isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5B21B6);
    final reading = ref.watch(liveLocationProvider).asData?.value;
    final isOnline = ref.watch(isOnlineProvider).asData?.value ?? true;
    final distanceMeters = reading == null
        ? null
        : HaversineCalculator.distanceMeters(
            lat1: reading.latitude,
            lng1: reading.longitude,
            lat2: widget.watch.latitude,
            lng2: widget.watch.longitude,
          );
    final isWithinRadius = distanceMeters != null &&
        distanceMeters <= EmptyHouseCheckinScreen.maxGeofenceMeters;
    final isMocked = reading?.isMocked ?? false;
    final canCapture =
        !_isSubmitting && reading != null && !isMocked && isWithinRadius;

    return Scaffold(
      appBar: AppBar(title: const Text('Pemeriksaan Rumah Kosong')),
      body: ListView(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: priorityBg,
              borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
            ),
            child: Padding(
              padding: const EdgeInsets.all(CivicTokens.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.home_work_outlined, color: priorityAccent, size: 20),
                      const SizedBox(width: CivicTokens.spaceSm),
                      Expanded(
                        child: Text(
                          'Pemeriksaan Rumah Kosong · Tanpa QR',
                          style: textTheme.labelLarge?.copyWith(color: priorityAccent),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: CivicTokens.spaceSm),
                  Text(widget.watch.houseLabel, style: textTheme.titleLarge),
                  if (widget.watch.residentName != null &&
                      widget.watch.residentName!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.watch.residentName!,
                      style: textTheme.bodyMedium?.copyWith(color: tokens.inkSecondary),
                    ),
                  ],
                  const SizedBox(height: CivicTokens.spaceXs),
                  Text(
                    'Periode pantauan: ${formatIndonesianDate(widget.watch.startDate)} - ${formatIndonesianDate(widget.watch.endDate)}',
                    style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: CivicTokens.spaceMd),
          ForensicStrip(
            entries: [
              ForensicEntry(
                label: 'Jarak ke Rumah',
                value: distanceMeters != null
                    ? '${distanceMeters.toStringAsFixed(0)} m (Maks 30 m)'
                    : 'Mencari GPS...',
                icon: Icons.my_location_outlined,
              ),
              ForensicEntry(
                label: 'Akurasi GPS',
                value: reading != null
                    ? '${reading.accuracyMeters.toStringAsFixed(0)} m'
                    : 'Menunggu',
                icon: Icons.gps_fixed_outlined,
              ),
              ForensicEntry(
                label: 'Mode Jaringan',
                value: isOnline ? 'Online' : 'Antrean Offline',
                icon: isOnline ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
              ),
            ],
          ),
          if (isMocked) ...[
            const SizedBox(height: CivicTokens.spaceMd),
            _alertBox(
              tokens.statusEmergencyTint,
              tokens.statusEmergencyText,
              Icons.gpp_bad_outlined,
              'Lokasi palsu terdeteksi. Matikan aplikasi lokasi tiruan sebelum mengambil foto pemeriksaan.',
            ),
          ] else if (distanceMeters != null && !isWithinRadius) ...[
            const SizedBox(height: CivicTokens.spaceMd),
            _alertBox(
              tokens.statusFlaggedTint,
              tokens.statusFlagged,
              Icons.near_me_disabled_outlined,
              'Anda berada ${distanceMeters.toStringAsFixed(0)} m dari rumah. Mendekat hingga dalam radius 30 m untuk mengaktifkan kamera.',
            ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: CivicTokens.spaceMd),
            _alertBox(
              _isError ? tokens.statusEmergencyTint : tokens.statusVerifiedTint,
              _isError ? tokens.statusEmergencyText : tokens.statusVerified,
              _isError ? Icons.error_outline : Icons.check_circle_outline,
              _statusMessage!,
            ),
          ],
          const SizedBox(height: CivicTokens.spaceMd),
          TextField(
            controller: _noteCtrl,
            enabled: !_isSubmitting,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Catatan Pemeriksaan (Opsional)',
              hintText: 'Contoh: Pagar terkunci rapat, lampu teras menyala normal',
            ),
          ),
          const SizedBox(height: CivicTokens.spaceSm),
          Text(
            'Hanya kamera langsung yang diizinkan agar pemilik rumah menerima bukti pemeriksaan terkini beserta waktu dan posisi GPS.',
            style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
          ),
          const SizedBox(height: CivicTokens.spaceXl),
          FilledButton.icon(
            onPressed: canCapture ? _captureAndSubmit : null,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(
              _isSubmitting
                  ? 'Mengirim Foto Pemeriksaan...'
                  : 'Ambil Foto Pemeriksaan Rumah',
            ),
          ),
        ],
      ),
    );
  }
}
