import 'package:flutter/material.dart';

/// V3 System Black & White color tokens matching `ronda_app/DESIGN.md` Section 11.
abstract final class AppColors {
  // System Light Mode tokens (pure white canvas + borderless soft surfaces).
  static const Color lightCanvas = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF4F6F9);
  static const Color lightSurfaceNested = Color(0xFFFFFFFF);
  static const Color lightSurfaceSubtle = Color(0xFFE8ECF2);
  static const Color lightInkPrimary = Color(0xFF0F172A);
  static const Color lightInkSecondary = Color(0xFF475569);
  static const Color lightBrandPrimary = Color(0xFF111827);
  static const Color lightOnBrandPrimary = Color(0xFFFFFFFF);
  static const Color lightDockBackground = Color(0xFF111827);
  static const Color lightDockInactive = Color(0xFFD4D4D8);
  static const Color lightAccentOperational = Color(0xFFB45309);
  static const Color lightAccentFill = Color(0xFFF59E0B);
  static const Color lightBorderHairline = Color(0xFFE2E8F0);
  static const Color lightBorderInteractive = Color(0xFF64748B);
  static const Color lightStatusVerified = Color(0xFF047857);
  static const Color lightStatusVerifiedTint = Color(0xFFECFDF5);
  static const Color lightStatusFlagged = Color(0xFF92400E);
  static const Color lightStatusFlaggedTint = Color(0xFFFEF3C7);
  static const Color lightStatusEmergency = Color(0xFFB91C1C);
  static const Color lightStatusEmergencyText = Color(0xFF991B1B);
  static const Color lightStatusEmergencyTint = Color(0xFFFEE2E2);
  static const Color lightStatusPriority = Color(0xFF5B21B6);
  static const Color lightStatusPriorityTint = Color(0xFFF3E8FF);

  // System Dark OLED Mode tokens (pure black canvas + borderless soft surfaces).
  static const Color darkCanvas = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF14161C);
  static const Color darkSurfaceElevated = Color(0xFF1E212B);
  static const Color darkInkPrimary = Color(0xFFF8FAFC);
  static const Color darkInkSecondary = Color(0xFFA1A1AA);
  static const Color darkBrandPrimary = Color(0xFFFFFFFF);
  static const Color darkOnBrandPrimary = Color(0xFF09090B);
  static const Color darkDockBackground = Color(0xFF1C1F26);
  static const Color darkDockInactive = Color(0xFFA1A1AA);
  static const Color darkAccentOperational = Color(0xFFF59E0B);
  static const Color darkAccentFill = Color(0xFFF59E0B);
  static const Color darkBorderHairline = Color(0xFF272B36);
  static const Color darkBorderInteractive = Color(0xFF71717A);
  static const Color darkStatusVerified = Color(0xFF34D399);
  static const Color darkStatusVerifiedTint = Color(0xFF0B2E26);
  static const Color darkStatusFlagged = Color(0xFFFBBF24);
  static const Color darkStatusFlaggedTint = Color(0xFF332207);
  static const Color darkStatusEmergency = Color(0xFFDC2626);
  static const Color darkStatusEmergencyText = Color(0xFFFCA5A5);
  static const Color darkStatusEmergencyTint = Color(0xFF3B1219);
  static const Color darkStatusPriority = Color(0xFFDDD6FE);
  static const Color darkStatusPriorityTint = Color(0xFF271745);

  // Ambient Mood Hero Widget tokens (WCAG AA verified on both Light & Dark canvases).
  static const Color ambientSkyStart = Color(0xFF075985);
  static const Color ambientSkyEnd = Color(0xFF0369A1);
  static const Color ambientSkySubtitle = Color(0xFFE0F2FE);
  static const Color ambientSkyCtaBg = Color(0xFFFFFFFF);
  static const Color ambientSkyCtaFg = Color(0xFF075985);

  static const Color ambientNightStart = Color(0xFF111827);
  static const Color ambientNightEnd = Color(0xFF1E1B4B);
  static const Color ambientNightSubtitle = Color(0xFFE2E8F0);
  static const Color ambientNightBadgeFg = Color(0xFFFBBF24);
  static const Color ambientNightCtaBg = Color(0xFFF59E0B);
  static const Color ambientNightCtaFg = Color(0xFF111827);

  static const Color ambientSosStart = Color(0xFFB91C1C);
  static const Color ambientSosEnd = Color(0xFFDC2626);
  static const Color ambientSosSubtitle = Color(0xFFFEE2E2);
  static const Color ambientSosCtaBg = Color(0xFFFFFFFF);
  static const Color ambientSosCtaFg = Color(0xFF991B1B);

  // Shared high-contrast invariants.
  static const Color dockActiveBg = Color(0xFFFFFFFF);
  static const Color dockActiveFg = Color(0xFF09090B);
  static const Color onEmergencySolid = Color(0xFFFFFFFF);
  static const Color photoScrim = Color(0xC709090B);
}
