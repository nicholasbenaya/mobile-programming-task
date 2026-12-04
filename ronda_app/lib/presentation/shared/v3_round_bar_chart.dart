import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/app_colors.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

/// Single patrol round compliance bar bucket for [V3RoundBarChart].
@immutable
class V3RoundBarBucket {
  const V3RoundBarBucket({
    required this.label,
    required this.complianceRatio,
    this.isActive = false,
    this.isPeakNight = false,
  });

  final String label;

  /// Normalized compliance ratio in `[0.0, 1.0]`.
  final double complianceRatio;
  final bool isActive;
  final bool isPeakNight;
}

/// Pure-Flutter minimalist rounded bar chart showing collective round compliance per window.
class V3RoundBarChart extends StatelessWidget {
  const V3RoundBarChart({
    super.key,
    required this.buckets,
    this.title = 'Kepatuhan per Ronde',
    this.subtitle = '2j Normal · 1j Rawan',
    this.barAreaHeight = 72,
  });

  final List<V3RoundBarBucket> buckets;
  final String title;
  final String? subtitle;
  final double barAreaHeight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final trackColor = isDark
        ? AppColors.darkSurfaceElevated
        : AppColors.lightSurfaceSubtle;
    final completedBarColor = isDark
        ? AppColors.darkStatusVerified
        : AppColors.ambientSkyEnd;
    const activeBarColor = AppColors.ambientNightCtaBg;

    final semanticSummary = buckets.isEmpty
        ? '$title: Belum ada data ronde.'
        : '$title: ${buckets.map((b) => '${b.label} ${(b.complianceRatio.clamp(0.0, 1.0) * 100).round()}%').join(', ')}';

    return Semantics(
      container: true,
      label: semanticSummary,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: CivicTokens.spaceSm,
                runSpacing: CivicTokens.spaceXs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(title, style: textTheme.titleMedium),
                  if (subtitle != null && subtitle!.trim().isNotEmpty)
                    Text(
                      subtitle!,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: CivicTokens.spaceMd),
              if (buckets.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: CivicTokens.spaceMd,
                  ),
                  child: Text(
                    'Belum ada data kepatuhan ronde pada periode ini.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                )
              else ...[
                SizedBox(
                  height: barAreaHeight,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _V3RoundBarsPainter(
                      buckets: buckets,
                      trackColor: trackColor,
                      completedBarColor: completedBarColor,
                      activeBarColor: activeBarColor,
                    ),
                  ),
                ),
                const SizedBox(height: CivicTokens.spaceSm),
                Row(
                  children: [
                    for (final bucket in buckets)
                      Expanded(
                        child: Text(
                          bucket.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: bucket.isActive
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: bucket.isActive
                                ? tokens.inkPrimary
                                : tokens.inkSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _V3RoundBarsPainter extends CustomPainter {
  const _V3RoundBarsPainter({
    required this.buckets,
    required this.trackColor,
    required this.completedBarColor,
    required this.activeBarColor,
  });

  final List<V3RoundBarBucket> buckets;
  final Color trackColor;
  final Color completedBarColor;
  final Color activeBarColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    final slotWidth = size.width / buckets.length;
    final barWidth = (slotWidth * 0.48).clamp(12.0, 28.0);
    final cornerRadius = Radius.circular((barWidth * 0.35).clamp(4.0, 10.0));

    final trackPaint = Paint()..color = trackColor;
    final completedPaint = Paint()..color = completedBarColor;
    final activePaint = Paint()..color = activeBarColor;

    for (var i = 0; i < buckets.length; i++) {
      final bucket = buckets[i];
      final ratio = bucket.complianceRatio.clamp(0.0, 1.0);
      final left = i * slotWidth + (slotWidth - barWidth) / 2;

      final trackRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, 0, barWidth, size.height),
        cornerRadius,
      );
      canvas.drawRRect(trackRect, trackPaint);

      if (ratio > 0) {
        final fillHeight = (size.height * ratio).clamp(8.0, size.height);
        final fillRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - fillHeight, barWidth, fillHeight),
          cornerRadius,
        );
        canvas.drawRRect(
          fillRect,
          bucket.isActive ? activePaint : completedPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _V3RoundBarsPainter oldDelegate) {
    return oldDelegate.buckets != buckets ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.completedBarColor != completedBarColor ||
        oldDelegate.activeBarColor != activeBarColor;
  }
}
