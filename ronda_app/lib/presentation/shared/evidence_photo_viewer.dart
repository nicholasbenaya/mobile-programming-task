import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

typedef EvidenceImageProviderResolver =
    ImageProvider<Object> Function(String signedUrl);

/// Optional Riverpod override allowing widget tests to supply in-memory images.
final evidenceImageProviderOverride =
    Provider<EvidenceImageProviderResolver?>((_) => null);

/// Proportional evidence photo thumbnail with loading/error states and tap-to-zoom viewer.
class EvidencePhotoPreview extends ConsumerWidget {
  const EvidencePhotoPreview({
    super.key,
    required this.signedUrlAsync,
    this.title = 'Pratinjau Foto Bukti',
    this.caption,
    this.aspectRatio = 16 / 9,
    this.borderRadius = CivicTokens.radiusControl,
    this.imageProviderOverride,
    this.onRetry,
  });

  final AsyncValue<String> signedUrlAsync;
  final String title;
  final String? caption;
  final double aspectRatio;
  final double borderRadius;
  final ImageProvider<Object>? imageProviderOverride;
  final VoidCallback? onRetry;

  Future<void> _openFullScreenViewer(
    BuildContext context,
    ImageProvider<Object> provider,
  ) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    return showDialog<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(
              title,
              style: textTheme.titleMedium?.copyWith(color: Colors.white),
            ),
            leading: IconButton(
              tooltip: 'Tutup Pratinjau',
              onPressed: () => Navigator.of(ctx).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: Image(
                      image: provider,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.broken_image_outlined,
                            size: 40,
                            color: Colors.white70,
                          ),
                          const SizedBox(height: CivicTokens.spaceSm),
                          Text(
                            'Foto bukti tidak dapat ditampilkan.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (caption != null && caption!.trim().isNotEmpty)
                ColoredBox(
                  color: tokens.photoScrim,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(CivicTokens.spaceLg),
                      child: Text(
                        caption!.trim(),
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(borderRadius);

    return ClipRRect(
      borderRadius: radius,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: signedUrlAsync.when(
          loading: () => ColoredBox(
            color: tokens.surfaceSubtle,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: tokens.brandPrimary,
                    ),
                  ),
                  const SizedBox(width: CivicTokens.spaceSm),
                  Text(
                    'Memuat foto bukti...',
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          error: (_, _) => ColoredBox(
            color: tokens.surfaceSubtle,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(CivicTokens.spaceMd),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.broken_image_outlined,
                      size: 26,
                      color: tokens.inkSecondary,
                    ),
                    const SizedBox(height: CivicTokens.spaceXs),
                    Text(
                      'Gagal memuat foto bukti',
                      style: textTheme.labelSmall?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                    if (onRetry != null) ...[
                      const SizedBox(height: CivicTokens.spaceXs),
                      TextButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Muat Ulang'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          data: (signedUrl) {
            final provider =
                imageProviderOverride ??
                ref.watch(evidenceImageProviderOverride)?.call(signedUrl) ??
                NetworkImage(signedUrl);
            return Material(
              color: tokens.surfaceSubtle,
              child: InkWell(
                onTap: () => _openFullScreenViewer(context, provider),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image(
                      image: provider,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return ColoredBox(
                          color: tokens.surfaceSubtle,
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: tokens.brandPrimary,
                              ),
                            ),
                          ),
                        );
                      },
                      errorBuilder: (_, _, _) => Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.broken_image_outlined,
                              size: 26,
                              color: tokens.inkSecondary,
                            ),
                            const SizedBox(height: CivicTokens.spaceXs),
                            Text(
                              'Gagal memuat foto bukti',
                              style: textTheme.labelSmall?.copyWith(
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: CivicTokens.spaceSm,
                      bottom: CivicTokens.spaceSm,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.photoScrim,
                            borderRadius: BorderRadius.circular(
                              CivicTokens.radiusChip,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: CivicTokens.spaceSm,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.zoom_out_map_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Perbesar',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
