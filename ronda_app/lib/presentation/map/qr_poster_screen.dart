import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_colors.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/checkpoint.dart';
import 'package:ronda_app/domain/models/site.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/providers/map_checkpoint_providers.dart';

/// Admin screen displaying a printable QR checkpoint poster with PDF/PNG export and token revocation.
class QrPosterScreen extends ConsumerStatefulWidget {
  const QrPosterScreen({
    super.key,
    required this.site,
    required this.checkpoint,
  });

  final Site site;
  final Checkpoint checkpoint;

  @override
  ConsumerState<QrPosterScreen> createState() => _QrPosterScreenState();
}

class _QrPosterScreenState extends ConsumerState<QrPosterScreen> {
  final GlobalKey _posterBoundaryKey = GlobalKey();
  AsyncValue<CheckpointQrPayload> _payloadState = const AsyncLoading();
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadPayload();
  }

  Future<void> _loadPayload() async {
    setState(() => _payloadState = const AsyncLoading());
    final next = await AsyncValue.guard(
      () => ref
          .read(checkpointActionControllerProvider.notifier)
          .getAdminQrPayload(widget.checkpoint.id),
    );
    if (!mounted) {
      return;
    }
    setState(() => _payloadState = next);
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmRegenerateToken() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buat Ulang Token QR?'),
        content: Text(
          'Stiker QR lama untuk ${widget.checkpoint.code} akan langsung dicabut dan ditolak sistem. Anda perlu mencetak dan menempelkan poster QR baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cabut & Buat Baru'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      final regenerated = await ref
          .read(checkpointActionControllerProvider.notifier)
          .regenerateQrToken(widget.checkpoint.id);
      if (!mounted) {
        return;
      }
      setState(() => _payloadState = AsyncData(regenerated));
      _showSnack(
        'Token QR baru (v${regenerated.qrTokenVersion}) aktif. Stiker lama dicabut.',
      );
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _exportPdf(CheckpointQrPayload payload) async {
    setState(() => _isBusy = true);
    try {
      await ref
          .read(qrPosterExporterProvider)
          .sharePdfPoster(
            site: widget.site,
            checkpoint: widget.checkpoint,
            payload: payload,
          );
      _showSnack('Poster PDF siap dibagikan atau dicetak.');
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _exportPng() async {
    setState(() => _isBusy = true);
    try {
      final boundary =
          _posterBoundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        throw const UnexpectedFailure(
          message: 'Poster QR belum siap dirender menjadi gambar PNG.',
        );
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw const UnexpectedFailure(
          message: 'Gagal mengonversi poster QR ke format PNG.',
        );
      }
      await ref
          .read(qrPosterExporterProvider)
          .sharePngPoster(
            site: widget.site,
            checkpoint: widget.checkpoint,
            pngBytes: byteData.buffer.asUint8List(),
          );
      _showSnack('Poster PNG siap dibagikan atau disimpan.');
    } catch (error) {
      _showSnack(AppFailure.fromException(error).message);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text('Poster QR ${widget.checkpoint.code}')),
      body: SafeArea(
        child: _payloadState.when(
          loading: () => const LoadingStateView(
            message: 'Menyiapkan kode QR bertanda tangan...',
            detail: 'Mengambil token aktif pos patroli dari server.',
          ),
          error: (error, _) => ErrorStateView.fromFailure(
            AppFailure.fromException(error),
            title: 'Gagal memuat kode QR pos',
            onRetry: _loadPayload,
          ),
          data: (payload) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(CivicTokens.spaceLg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RepaintBoundary(
                        key: _posterBoundaryKey,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.lightSurface,
                            borderRadius: BorderRadius.circular(
                              CivicTokens.radiusCard,
                            ),
                            border: Border.all(
                              color: AppColors.lightBrandPrimary,
                              width: 2,
                            ),
                          ),
                          padding: const EdgeInsets.all(CivicTokens.spaceXl),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: CivicTokens.spaceMd,
                                  vertical: CivicTokens.spaceSm,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.lightBrandPrimary,
                                  borderRadius: BorderRadius.circular(
                                    CivicTokens.radiusChip,
                                  ),
                                ),
                                child: Text(
                                  'RONDADIGITAL · TITIK PATROLI RESMI',
                                  textAlign: TextAlign.center,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: AppColors.lightOnBrandPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: CivicTokens.spaceMd),
                              Text(
                                widget.site.name,
                                textAlign: TextAlign.center,
                                style: textTheme.titleLarge?.copyWith(
                                  color: AppColors.lightInkPrimary,
                                ),
                              ),
                              if (widget.site.addressSummary.trim().isNotEmpty)
                                Text(
                                  widget.site.addressSummary,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: AppColors.lightInkSecondary,
                                  ),
                                ),
                              const SizedBox(height: CivicTokens.spaceLg),
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(
                                      color: AppColors.lightBorderHairline,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      CivicTokens.radiusControl,
                                    ),
                                  ),
                                  child: QrImageView(
                                    data: payload.qrPayload,
                                    version: QrVersions.auto,
                                    size: 210,
                                    backgroundColor: Colors.white,
                                    eyeStyle: const QrEyeStyle(
                                      eyeShape: QrEyeShape.square,
                                      color: AppColors.lightInkPrimary,
                                    ),
                                    dataModuleStyle: const QrDataModuleStyle(
                                      dataModuleShape:
                                          QrDataModuleShape.square,
                                      color: AppColors.lightInkPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: CivicTokens.spaceLg),
                              Text(
                                widget.checkpoint.code,
                                textAlign: TextAlign.center,
                                style: tokens.forensicMono.copyWith(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.lightBrandPrimary,
                                ),
                              ),
                              const SizedBox(height: CivicTokens.spaceXs),
                              Text(
                                widget.checkpoint.name,
                                textAlign: TextAlign.center,
                                style: textTheme.titleMedium?.copyWith(
                                  color: AppColors.lightInkPrimary,
                                ),
                              ),
                              if (widget.checkpoint.description
                                  .trim()
                                  .isNotEmpty) ...[
                                const SizedBox(height: CivicTokens.spaceXs),
                                Text(
                                  widget.checkpoint.description,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: AppColors.lightInkSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: CivicTokens.spaceMd),
                              Text(
                                '${ForensicStrip.formatCoordinates(widget.checkpoint.latitude, widget.checkpoint.longitude)} · Radius ${widget.checkpoint.radiusMeters} m · Token v${payload.qrTokenVersion}',
                                textAlign: TextAlign.center,
                                style: tokens.forensicMono.copyWith(
                                  fontSize: 11.5,
                                  color: AppColors.lightInkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: CivicTokens.spaceXl),
                      FilledButton.icon(
                        onPressed: _isBusy ? null : () => _exportPdf(payload),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Ekspor Poster PDF'),
                      ),
                      const SizedBox(height: CivicTokens.spaceSm),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _exportPng,
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('Ekspor Gambar PNG'),
                      ),
                      const SizedBox(height: CivicTokens.spaceLg),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _confirmRegenerateToken,
                        icon: Icon(
                          Icons.autorenew_rounded,
                          color: tokens.statusEmergencyText,
                        ),
                        label: Text(
                          'Buat Ulang Token QR',
                          style: TextStyle(color: tokens.statusEmergencyText),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
