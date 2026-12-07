import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/app_colors.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

/// Atmospheric operational moods for [V3AmbientHeroCard] (DESIGN.md Section 11.1).
enum V3HeroMood {
  /// Daytime / normal 2-hour round (Deep Pine-Slate gradient).
  daytimeSky,

  /// Peak night 00:00 - 04:59 1-hour round (Night Graphite + Muted Brass CTA).
  peakNightIndigoAmber,

  /// Active emergency SOS (Crimson gradient).
  activeSosCrimson,
}

@immutable
class _HeroMoodPalette {
  const _HeroMoodPalette({
    required this.gradientStart,
    required this.gradientEnd,
    required this.titleColor,
    required this.subtitleColor,
    required this.eyebrowBg,
    required this.eyebrowFg,
    required this.trailingBg,
    required this.trailingFg,
    required this.ctaBg,
    required this.ctaFg,
  });

  final Color gradientStart;
  final Color gradientEnd;
  final Color titleColor;
  final Color subtitleColor;
  final Color eyebrowBg;
  final Color eyebrowFg;
  final Color trailingBg;
  final Color trailingFg;
  final Color ctaBg;
  final Color ctaFg;
}

/// Borderless V3 Ambient Mood Hero Card carrying patrol urgency on top of neutral B/W canvases.
class V3AmbientHeroCard extends StatelessWidget {
  const V3AmbientHeroCard({
    super.key,
    required this.mood,
    required this.title,
    this.subtitle,
    this.eyebrowLabel,
    this.eyebrowIcon,
    this.trailingBadgeLabel,
    this.bodySlot,
    this.primaryActionLabel,
    this.primaryActionIcon,
    this.onPrimaryAction,
  });

  final V3HeroMood mood;
  final String title;
  final String? subtitle;
  final String? eyebrowLabel;
  final IconData? eyebrowIcon;
  final String? trailingBadgeLabel;
  final Widget? bodySlot;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;

  static _HeroMoodPalette _paletteFor(V3HeroMood mood) {
    return switch (mood) {
      V3HeroMood.daytimeSky => const _HeroMoodPalette(
        gradientStart: AppColors.ambientSkyStart,
        gradientEnd: AppColors.ambientSkyEnd,
        titleColor: Colors.white,
        subtitleColor: AppColors.ambientSkySubtitle,
        eyebrowBg: AppColors.ambientSkyCtaBg,
        eyebrowFg: AppColors.ambientSkyCtaFg,
        trailingBg: Color(0x33FFFFFF),
        trailingFg: Colors.white,
        ctaBg: AppColors.ambientSkyCtaBg,
        ctaFg: AppColors.ambientSkyCtaFg,
      ),
      V3HeroMood.peakNightIndigoAmber => const _HeroMoodPalette(
        gradientStart: AppColors.ambientNightStart,
        gradientEnd: AppColors.ambientNightEnd,
        titleColor: Colors.white,
        subtitleColor: AppColors.ambientNightSubtitle,
        eyebrowBg: Color(0x33D4A857),
        eyebrowFg: AppColors.ambientNightBadgeFg,
        trailingBg: AppColors.darkStatusFlaggedTint,
        trailingFg: AppColors.ambientNightBadgeFg,
        ctaBg: AppColors.ambientNightCtaBg,
        ctaFg: AppColors.ambientNightCtaFg,
      ),
      V3HeroMood.activeSosCrimson => const _HeroMoodPalette(
        gradientStart: AppColors.ambientSosStart,
        gradientEnd: AppColors.ambientSosEnd,
        titleColor: Colors.white,
        subtitleColor: AppColors.ambientSosSubtitle,
        eyebrowBg: AppColors.ambientSosCtaBg,
        eyebrowFg: AppColors.ambientSosCtaFg,
        trailingBg: Color(0x33FFFFFF),
        trailingFg: Colors.white,
        ctaBg: AppColors.ambientSosCtaBg,
        ctaFg: AppColors.ambientSosCtaFg,
      ),
    };
  }

  /// Exposes the primary gradient start color for theme and contrast verification.
  static Color primarySurfaceColorFor(V3HeroMood mood) =>
      _paletteFor(mood).gradientEnd;

  /// Exposes the primary foreground color for theme and contrast verification.
  static Color primaryTextColorFor(V3HeroMood mood) =>
      _paletteFor(mood).titleColor;

  /// Exposes the primary CTA background color for theme and contrast verification.
  static Color ctaBackgroundFor(V3HeroMood mood) => _paletteFor(mood).ctaBg;

  /// Exposes the primary CTA foreground color for theme and contrast verification.
  static Color ctaForegroundFor(V3HeroMood mood) => _paletteFor(mood).ctaFg;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(mood);
    final textTheme = Theme.of(context).textTheme;
    final hasEyebrow = eyebrowLabel != null && eyebrowLabel!.trim().isNotEmpty;
    final hasTrailing =
        trailingBadgeLabel != null && trailingBadgeLabel!.trim().isNotEmpty;
    final hasAction =
        primaryActionLabel != null &&
        primaryActionLabel!.trim().isNotEmpty &&
        onPrimaryAction != null;

    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.gradientStart, palette.gradientEnd],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceXl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasEyebrow || hasTrailing) ...[
                Wrap(
                  spacing: CivicTokens.spaceSm,
                  runSpacing: CivicTokens.spaceSm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (hasEyebrow)
                      _HeroPill(
                        label: eyebrowLabel!,
                        icon: eyebrowIcon,
                        background: palette.eyebrowBg,
                        foreground: palette.eyebrowFg,
                      ),
                    if (hasTrailing)
                      _HeroPill(
                        label: trailingBadgeLabel!,
                        background: palette.trailingBg,
                        foreground: palette.trailingFg,
                      ),
                  ],
                ),
                const SizedBox(height: CivicTokens.spaceMd),
              ],
              Text(
                title,
                style: textTheme.headlineMedium?.copyWith(
                  color: palette.titleColor,
                  fontSize: 20,
                  height: 1.25,
                ),
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                const SizedBox(height: CivicTokens.spaceXs + 2),
                Text(
                  subtitle!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: palette.subtitleColor,
                  ),
                ),
              ],
              if (bodySlot != null) ...[
                const SizedBox(height: CivicTokens.spaceMd),
                bodySlot!,
              ],
              if (hasAction) ...[
                const SizedBox(height: CivicTokens.spaceLg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onPrimaryAction,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.ctaBg,
                      foregroundColor: palette.ctaFg,
                      minimumSize: const Size(
                        CivicTokens.minTapTarget,
                        CivicTokens.minTapTarget,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          CivicTokens.radiusControl,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: CivicTokens.spaceLg,
                        vertical: 13,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (primaryActionIcon != null) ...[
                          Icon(primaryActionIcon, size: 18),
                          const SizedBox(width: CivicTokens.spaceSm),
                        ],
                        Flexible(
                          child: Text(
                            primaryActionLabel!,
                            textAlign: TextAlign.center,
                            style: textTheme.labelLarge?.copyWith(
                              color: palette.ctaFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: foreground),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
