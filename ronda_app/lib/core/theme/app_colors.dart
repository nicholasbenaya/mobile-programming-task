import 'package:flutter/material.dart';

/// Warm Graphite & Deep Pine-Slate color tokens matching `ronda_app/DESIGN.md` Section 11.
abstract final class AppColors {
  // Light Mode tokens (Warm Alabaster canvas + Deep Pine-Slate brand).
  static const Color lightCanvas = Color(0xFFF8F9FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceNested = Color(0xFFF3F5F7);
  static const Color lightSurfaceSubtle = Color(0xFFE9ECEF);
  static const Color lightInkPrimary = Color(0xFF181A1B);
  static const Color lightInkSecondary = Color(0xFF525860);
  static const Color lightBrandPrimary = Color(0xFF1E3A3A);
  static const Color lightOnBrandPrimary = Color(0xFFFFFFFF);
  static const Color lightDockBackground = Color(0xFF181B1F);
  static const Color lightDockActiveBg = Color(0xFFFFFFFF);
  static const Color lightDockActiveFg = Color(0xFF181A1B);
  static const Color lightDockInactive = Color(0xFFC9CFD6);
  static const Color lightAccentOperational = Color(0xFF8A5A19);
  static const Color lightAccentFill = Color(0xFFD4A359);
  static const Color lightOnAccentFill = Color(0xFF181A1B);
  static const Color lightBorderHairline = Color(0xFFE2E6EA);
  static const Color lightBorderInteractive = Color(0xFF687078);
  static const Color lightStatusVerified = Color(0xFF047857);
  static const Color lightStatusVerifiedTint = Color(0xFFECFDF5);
  static const Color lightStatusFlagged = Color(0xFF92400E);
  static const Color lightStatusFlaggedTint = Color(0xFFFEF3C7);
  static const Color lightStatusEmergency = Color(0xFFB91C1C);
  static const Color lightStatusEmergencyText = Color(0xFF991B1B);
  static const Color lightStatusEmergencyTint = Color(0xFFFEE2E2);
  static const Color lightStatusPriority = Color(0xFF1E3A3A);
  static const Color lightStatusPriorityTint = Color(0xFFE6EFEF);

  // Dark Mode tokens (Warm Graphite canvas + Mist Slate brand).
  static const Color darkCanvas = Color(0xFF111315);
  static const Color darkSurface = Color(0xFF181B1F);
  static const Color darkSurfaceElevated = Color(0xFF21262D);
  static const Color darkInkPrimary = Color(0xFFF3F4F6);
  static const Color darkInkSecondary = Color(0xFFA0A6B1);
  static const Color darkBrandPrimary = Color(0xFFE8ECEF);
  static const Color darkOnBrandPrimary = Color(0xFF111315);
  static const Color darkDockBackground = Color(0xFF1F242B);
  static const Color darkDockActiveBg = Color(0xFFE8ECEF);
  static const Color darkDockActiveFg = Color(0xFF111315);
  static const Color darkDockInactive = Color(0xFFA0A6B1);
  static const Color darkAccentOperational = Color(0xFFD4A857);
  static const Color darkAccentFill = Color(0xFFC89B54);
  static const Color darkOnAccentFill = Color(0xFF111315);
  static const Color darkBorderHairline = Color(0xFF262C34);
  static const Color darkBorderInteractive = Color(0xFF6E7681);
  static const Color darkStatusVerified = Color(0xFF34D399);
  static const Color darkStatusVerifiedTint = Color(0xFF0B2E26);
  static const Color darkStatusFlagged = Color(0xFFFBBF24);
  static const Color darkStatusFlaggedTint = Color(0xFF332207);
  static const Color darkStatusEmergency = Color(0xFFDC2626);
  static const Color darkStatusEmergencyText = Color(0xFFFCA5A5);
  static const Color darkStatusEmergencyTint = Color(0xFF3B1219);
  static const Color darkStatusPriority = Color(0xFFA7D3CE);
  static const Color darkStatusPriorityTint = Color(0xFF192B2B);

  // Ambient Mood Hero Widget tokens (WCAG AA verified on Light & Dark canvases).
  static const Color ambientSkyStart = Color(0xFF1E3A3A);
  static const Color ambientSkyEnd = Color(0xFF264646);
  static const Color ambientSkySubtitle = Color(0xFFE2ECE9);
  static const Color ambientSkyCtaBg = Color(0xFFFFFFFF);
  static const Color ambientSkyCtaFg = Color(0xFF1E3A3A);

  static const Color ambientNightStart = Color(0xFF161B22);
  static const Color ambientNightEnd = Color(0xFF1B222C);
  static const Color ambientNightSubtitle = Color(0xFFE2E8F0);
  static const Color ambientNightBadgeFg = Color(0xFFD4A857);
  static const Color ambientNightCtaBg = Color(0xFFC89B54);
  static const Color ambientNightCtaFg = Color(0xFF111315);

  static const Color ambientSosStart = Color(0xFFB91C1C);
  static const Color ambientSosEnd = Color(0xFFDC2626);
  static const Color ambientSosSubtitle = Color(0xFFFEE2E2);
  static const Color ambientSosCtaBg = Color(0xFFFFFFFF);
  static const Color ambientSosCtaFg = Color(0xFF991B1B);

  // Shared high-contrast invariants and compatibility aliases.
  static const Color dockActiveBg = lightDockActiveBg;
  static const Color dockActiveFg = lightDockActiveFg;
  static const Color onEmergencySolid = Color(0xFFFFFFFF);
  static const Color photoScrim = Color(0xC709090B);
}
