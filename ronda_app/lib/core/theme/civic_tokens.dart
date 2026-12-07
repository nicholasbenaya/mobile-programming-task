import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/app_colors.dart';

/// Semantic Warm Graphite & Deep Pine-Slate design tokens exposed via [ThemeExtension].
@immutable
class CivicTokens extends ThemeExtension<CivicTokens> {
  const CivicTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.surfaceElevated,
    this.surfaceNested = AppColors.lightSurfaceNested,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.brandPrimary,
    required this.onBrandPrimary,
    required this.accentOperational,
    required this.accentFill,
    required this.onAccentFill,
    required this.borderHairline,
    required this.borderInteractive,
    required this.statusVerified,
    required this.statusVerifiedTint,
    required this.statusFlagged,
    required this.statusFlaggedTint,
    required this.statusEmergency,
    required this.onStatusEmergency,
    required this.statusEmergencyText,
    required this.statusEmergencyTint,
    required this.statusOffline,
    required this.statusOfflineTint,
    this.statusPriority = AppColors.lightStatusPriority,
    this.statusPriorityTint = AppColors.lightStatusPriorityTint,
    this.dockBackground = AppColors.lightDockBackground,
    this.dockActiveBackground = AppColors.lightDockActiveBg,
    this.dockActiveForeground = AppColors.lightDockActiveFg,
    this.dockInactiveForeground = AppColors.lightDockInactive,
    required this.photoScrim,
    required this.forensicMono,
  });

  // Spacing scale from DESIGN.md.
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 20;
  static const double spaceSection = 24;
  static const double space2xl = 32;

  // Proportional radius hierarchy (DESIGN.md Section 11).
  static const double radiusChip = 10;
  static const double radiusControl = 12;
  static const double radiusBento = 16;
  static const double radiusCard = 18;
  static const double radiusSheet = 24;
  static const double radiusFull = 999;

  // Minimum mobile tap targets.
  static const double minTapTarget = 48;
  static const double minCompactTapTarget = 44;

  static const String monoFontFamily = 'JetBrains Mono';

  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color surfaceElevated;
  final Color surfaceNested;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color brandPrimary;
  final Color onBrandPrimary;
  final Color accentOperational;
  final Color accentFill;
  final Color onAccentFill;
  final Color borderHairline;
  final Color borderInteractive;
  final Color statusVerified;
  final Color statusVerifiedTint;
  final Color statusFlagged;
  final Color statusFlaggedTint;
  final Color statusEmergency;
  final Color onStatusEmergency;
  final Color statusEmergencyText;
  final Color statusEmergencyTint;
  final Color statusOffline;
  final Color statusOfflineTint;
  final Color statusPriority;
  final Color statusPriorityTint;
  final Color dockBackground;
  final Color dockActiveBackground;
  final Color dockActiveForeground;
  final Color dockInactiveForeground;
  final Color photoScrim;
  final TextStyle forensicMono;

  static const CivicTokens light = CivicTokens(
    canvas: AppColors.lightCanvas,
    surface: AppColors.lightSurface,
    surfaceSubtle: AppColors.lightSurfaceSubtle,
    surfaceElevated: AppColors.lightSurface,
    surfaceNested: AppColors.lightSurfaceNested,
    inkPrimary: AppColors.lightInkPrimary,
    inkSecondary: AppColors.lightInkSecondary,
    brandPrimary: AppColors.lightBrandPrimary,
    onBrandPrimary: AppColors.lightOnBrandPrimary,
    accentOperational: AppColors.lightAccentOperational,
    accentFill: AppColors.lightAccentFill,
    onAccentFill: AppColors.lightOnAccentFill,
    borderHairline: AppColors.lightBorderHairline,
    borderInteractive: AppColors.lightBorderInteractive,
    statusVerified: AppColors.lightStatusVerified,
    statusVerifiedTint: AppColors.lightStatusVerifiedTint,
    statusFlagged: AppColors.lightStatusFlagged,
    statusFlaggedTint: AppColors.lightStatusFlaggedTint,
    statusEmergency: AppColors.lightStatusEmergency,
    onStatusEmergency: AppColors.onEmergencySolid,
    statusEmergencyText: AppColors.lightStatusEmergencyText,
    statusEmergencyTint: AppColors.lightStatusEmergencyTint,
    statusOffline: AppColors.lightInkSecondary,
    statusOfflineTint: AppColors.lightSurfaceSubtle,
    statusPriority: AppColors.lightStatusPriority,
    statusPriorityTint: AppColors.lightStatusPriorityTint,
    dockBackground: AppColors.lightDockBackground,
    dockActiveBackground: AppColors.lightDockActiveBg,
    dockActiveForeground: AppColors.lightDockActiveFg,
    dockInactiveForeground: AppColors.lightDockInactive,
    photoScrim: AppColors.photoScrim,
    forensicMono: TextStyle(
      fontFamily: monoFontFamily,
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.35,
      color: AppColors.lightInkPrimary,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );

  static const CivicTokens dark = CivicTokens(
    canvas: AppColors.darkCanvas,
    surface: AppColors.darkSurface,
    surfaceSubtle: AppColors.darkSurfaceElevated,
    surfaceElevated: AppColors.darkSurfaceElevated,
    surfaceNested: AppColors.darkSurfaceElevated,
    inkPrimary: AppColors.darkInkPrimary,
    inkSecondary: AppColors.darkInkSecondary,
    brandPrimary: AppColors.darkBrandPrimary,
    onBrandPrimary: AppColors.darkOnBrandPrimary,
    accentOperational: AppColors.darkAccentOperational,
    accentFill: AppColors.darkAccentFill,
    onAccentFill: AppColors.darkOnAccentFill,
    borderHairline: AppColors.darkBorderHairline,
    borderInteractive: AppColors.darkBorderInteractive,
    statusVerified: AppColors.darkStatusVerified,
    statusVerifiedTint: AppColors.darkStatusVerifiedTint,
    statusFlagged: AppColors.darkStatusFlagged,
    statusFlaggedTint: AppColors.darkStatusFlaggedTint,
    statusEmergency: AppColors.darkStatusEmergency,
    onStatusEmergency: AppColors.onEmergencySolid,
    statusEmergencyText: AppColors.darkStatusEmergencyText,
    statusEmergencyTint: AppColors.darkStatusEmergencyTint,
    statusOffline: AppColors.darkInkSecondary,
    statusOfflineTint: AppColors.darkSurfaceElevated,
    statusPriority: AppColors.darkStatusPriority,
    statusPriorityTint: AppColors.darkStatusPriorityTint,
    dockBackground: AppColors.darkDockBackground,
    dockActiveBackground: AppColors.darkDockActiveBg,
    dockActiveForeground: AppColors.darkDockActiveFg,
    dockInactiveForeground: AppColors.darkDockInactive,
    photoScrim: AppColors.photoScrim,
    forensicMono: TextStyle(
      fontFamily: monoFontFamily,
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.35,
      color: AppColors.darkInkPrimary,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );

  @override
  CivicTokens copyWith({
    Color? canvas, Color? surface, Color? surfaceSubtle, Color? surfaceElevated,
    Color? surfaceNested, Color? inkPrimary, Color? inkSecondary, Color? brandPrimary,
    Color? onBrandPrimary, Color? accentOperational, Color? accentFill, Color? onAccentFill,
    Color? borderHairline, Color? borderInteractive, Color? statusVerified,
    Color? statusVerifiedTint, Color? statusFlagged, Color? statusFlaggedTint,
    Color? statusEmergency, Color? onStatusEmergency, Color? statusEmergencyText,
    Color? statusEmergencyTint, Color? statusOffline, Color? statusOfflineTint,
    Color? statusPriority, Color? statusPriorityTint, Color? dockBackground,
    Color? dockActiveBackground, Color? dockActiveForeground, Color? dockInactiveForeground,
    Color? photoScrim, TextStyle? forensicMono,
  }) {
    return CivicTokens(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceNested: surfaceNested ?? this.surfaceNested,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      onBrandPrimary: onBrandPrimary ?? this.onBrandPrimary,
      accentOperational: accentOperational ?? this.accentOperational,
      accentFill: accentFill ?? this.accentFill,
      onAccentFill: onAccentFill ?? this.onAccentFill,
      borderHairline: borderHairline ?? this.borderHairline,
      borderInteractive: borderInteractive ?? this.borderInteractive,
      statusVerified: statusVerified ?? this.statusVerified,
      statusVerifiedTint: statusVerifiedTint ?? this.statusVerifiedTint,
      statusFlagged: statusFlagged ?? this.statusFlagged,
      statusFlaggedTint: statusFlaggedTint ?? this.statusFlaggedTint,
      statusEmergency: statusEmergency ?? this.statusEmergency,
      onStatusEmergency: onStatusEmergency ?? this.onStatusEmergency,
      statusEmergencyText: statusEmergencyText ?? this.statusEmergencyText,
      statusEmergencyTint: statusEmergencyTint ?? this.statusEmergencyTint,
      statusOffline: statusOffline ?? this.statusOffline,
      statusOfflineTint: statusOfflineTint ?? this.statusOfflineTint,
      statusPriority: statusPriority ?? this.statusPriority,
      statusPriorityTint: statusPriorityTint ?? this.statusPriorityTint,
      dockBackground: dockBackground ?? this.dockBackground,
      dockActiveBackground: dockActiveBackground ?? this.dockActiveBackground,
      dockActiveForeground: dockActiveForeground ?? this.dockActiveForeground,
      dockInactiveForeground: dockInactiveForeground ?? this.dockInactiveForeground,
      photoScrim: photoScrim ?? this.photoScrim,
      forensicMono: forensicMono ?? this.forensicMono,
    );
  }

  @override
  CivicTokens lerp(covariant ThemeExtension<CivicTokens>? other, double t) {
    if (other is! CivicTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return CivicTokens(
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      surfaceSubtle: l(surfaceSubtle, other.surfaceSubtle),
      surfaceElevated: l(surfaceElevated, other.surfaceElevated),
      surfaceNested: l(surfaceNested, other.surfaceNested),
      inkPrimary: l(inkPrimary, other.inkPrimary),
      inkSecondary: l(inkSecondary, other.inkSecondary),
      brandPrimary: l(brandPrimary, other.brandPrimary),
      onBrandPrimary: l(onBrandPrimary, other.onBrandPrimary),
      accentOperational: l(accentOperational, other.accentOperational),
      accentFill: l(accentFill, other.accentFill),
      onAccentFill: l(onAccentFill, other.onAccentFill),
      borderHairline: l(borderHairline, other.borderHairline),
      borderInteractive: l(borderInteractive, other.borderInteractive),
      statusVerified: l(statusVerified, other.statusVerified),
      statusVerifiedTint: l(statusVerifiedTint, other.statusVerifiedTint),
      statusFlagged: l(statusFlagged, other.statusFlagged),
      statusFlaggedTint: l(statusFlaggedTint, other.statusFlaggedTint),
      statusEmergency: l(statusEmergency, other.statusEmergency),
      onStatusEmergency: l(onStatusEmergency, other.onStatusEmergency),
      statusEmergencyText: l(statusEmergencyText, other.statusEmergencyText),
      statusEmergencyTint: l(statusEmergencyTint, other.statusEmergencyTint),
      statusOffline: l(statusOffline, other.statusOffline),
      statusOfflineTint: l(statusOfflineTint, other.statusOfflineTint),
      statusPriority: l(statusPriority, other.statusPriority),
      statusPriorityTint: l(statusPriorityTint, other.statusPriorityTint),
      dockBackground: l(dockBackground, other.dockBackground),
      dockActiveBackground: l(dockActiveBackground, other.dockActiveBackground),
      dockActiveForeground: l(dockActiveForeground, other.dockActiveForeground),
      dockInactiveForeground: l(dockInactiveForeground, other.dockInactiveForeground),
      photoScrim: l(photoScrim, other.photoScrim),
      forensicMono: TextStyle.lerp(forensicMono, other.forensicMono, t) ?? forensicMono,
    );
  }
}

extension CivicTokensBuildContext on BuildContext {
  CivicTokens get civicTokens {
    final extension = Theme.of(this).extension<CivicTokens>();
    if (extension != null) return extension;
    return Theme.of(this).brightness == Brightness.dark ? CivicTokens.dark : CivicTokens.light;
  }
}
