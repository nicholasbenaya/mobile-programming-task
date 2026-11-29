import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkin.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/domain/services/qr_codec.dart';
import 'package:ronda_app/presentation/checkin/forensic_camera_screen.dart';

typedef QrScannerViewBuilder =
    Widget Function(
      BuildContext context,
      ValueChanged<String> onCodeDetected,
      bool torchEnabled,
    );

/// Step 1 of Officer check-in: full-screen QR viewfinder with torch toggle and strict validation.
class QrScanScreen extends ConsumerStatefulWidget {
  const QrScanScreen({
    super.key,
    required this.site,
    required this.checkpoints,
    this.expectedCheckpoint,
    this.scannerBuilder,
  });

  final Site site;
  final List<Checkpoint> checkpoints;
  final Checkpoint? expectedCheckpoint;
  final QrScannerViewBuilder? scannerBuilder;

  @override
  ConsumerState<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends ConsumerState<QrScanScreen> {
  MobileScannerController? _controller;
  bool _torchEnabled = false;
  bool _isProcessing = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    if (widget.scannerBuilder == null) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
      );
    }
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
      } catch (_) {
        // Ignore devices without a physical flash hardware unit.
      }
    }
    if (mounted) {
      setState(() => _torchEnabled = next);
    }
  }

  Future<void> _handleDecodedRaw(String rawValue) async {
    if (_isProcessing) {
      return;
    }

    final parsed = QrCodec.tryParse(rawValue);
    if (parsed == null) {
      setState(() {
        _validationError =
            'Format stiker QR tidak dikenali. Pastikan memindai stiker resmi RondaDigital.';
      });
      return;
    }

    if (parsed.siteId != widget.site.id.toLowerCase()) {
      setState(() {
        _validationError =
            'Stiker QR ini terdaftar untuk wilayah lain, bukan ${widget.site.name}.';
      });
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
      setState(() {
        _validationError =
            'Pos patroli pada stiker QR tidak aktif atau tidak ditemukan.';
      });
      return;
    }

    if (widget.expectedCheckpoint != null &&
        matched.id.toLowerCase() !=
            widget.expectedCheckpoint!.id.toLowerCase()) {
      setState(() {
        _validationError =
            'Stiker QR milik ${matched!.code}, bukan ${widget.expectedCheckpoint!.code}.';
      });
      return;
    }

    if (parsed.tokenVersion != matched.qrTokenVersion) {
      setState(() {
        _validationError =
            'Stiker QR versi v${parsed.tokenVersion} sudah dicabut. Gunakan stiker v${matched!.qrTokenVersion}.';
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _validationError = null;
    });

    // Immediately advance to Step 2 (mandatory live camera photo); cannot bypass photo capture.
    final outcome = await Navigator.of(context).push<CheckinSubmitOutcome>(
      MaterialPageRoute<CheckinSubmitOutcome>(
        builder: (_) => ForensicCameraScreen(
          site: widget.site,
          checkpoint: matched!,
          qrRawPayload: parsed.rawPayload,
        ),
      ),
    );

    if (!mounted) {
      return;
    }

    if (outcome != null) {
      Navigator.of(context).pop(outcome);
    } else {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.expectedCheckpoint != null
              ? 'Scan QR ${widget.expectedCheckpoint!.code}'
              : 'Scan Pos Patroli',
        ),
        actions: [
          IconButton(
            tooltip: _torchEnabled ? 'Matikan senter' : 'Nyalakan senter',
            onPressed: _toggleTorch,
            icon: Icon(
              _torchEnabled ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              color: _torchEnabled ? tokens.accentOperational : null,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.surface,
                border: Border(
                  bottom: BorderSide(color: tokens.borderHairline),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CivicTokens.spaceLg,
                  vertical: CivicTokens.spaceMd,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Langkah 1 dari 3: Pindai Stiker QR',
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.accentOperational,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Arahkan kamera ke stiker QR di pos patroli.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.scannerBuilder != null)
                    widget.scannerBuilder!(
                      context,
                      _handleDecodedRaw,
                      _torchEnabled,
                    )
                  else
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
                    ),
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 240,
                        height: 240,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            CivicTokens.radiusCard,
                          ),
                          border: Border.all(
                            color: tokens.accentFill,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_validationError != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.statusEmergencyTint,
                  border: Border(
                    top: BorderSide(
                      color: tokens.statusEmergencyText.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(CivicTokens.spaceLg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: tokens.statusEmergencyText,
                      ),
                      const SizedBox(width: CivicTokens.spaceSm),
                      Expanded(
                        child: Text(
                          _validationError!,
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.statusEmergencyText,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _validationError = null),
                        child: const Text('Tutup'),
                      ),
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
