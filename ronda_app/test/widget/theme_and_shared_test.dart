import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ronda_app/app.dart';
import 'package:ronda_app/core/errors/app_failure.dart';
import 'package:ronda_app/core/theme/app_colors.dart';
import 'package:ronda_app/core/theme/app_theme.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/presentation/shared/forensic_strip.dart';
import 'package:ronda_app/presentation/shared/state_views.dart';
import 'package:ronda_app/presentation/shared/status_badge.dart';
import 'package:ronda_app/presentation/shared/v3_ambient_hero_card.dart';
import 'package:ronda_app/presentation/shared/v3_bento_metric_tile.dart';
import 'package:ronda_app/presentation/shared/v3_floating_pill_dock.dart';
import 'package:ronda_app/presentation/shared/v3_round_bar_chart.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(color.r);
  final g = linearize(color.g);
  final b = linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color foreground, Color background) {
  final l1 = _relativeLuminance(foreground);
  final l2 = _relativeLuminance(background);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  Future<void> setNarrowPhoneSurface(
    WidgetTester tester, {
    double width = 360,
    double height = 640,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Widget wrapInTheme({
    required ThemeData theme,
    required Widget child,
    double textScale = 1.0,
  }) {
    return MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: SafeArea(child: child)),
      ),
    );
  }

  group('Warm Graphite & Deep Pine-Slate theme tokens', () {
    test(
      'Light Mode tokens match DESIGN.md Section 11 with proportional radii and crisp input borders',
      () {
        final theme = AppTheme.light();
        final tokens = theme.extension<CivicTokens>()!;

        expect(theme.brightness, Brightness.light);
        expect(theme.scaffoldBackgroundColor, const Color(0xFFF8F9FA));
        expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
        expect(theme.colorScheme.onSurface, const Color(0xFF181A1B));
        expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF525860));
        expect(theme.colorScheme.primary, const Color(0xFF1E3A3A));
        expect(theme.colorScheme.onPrimary, const Color(0xFFFFFFFF));
        expect(theme.colorScheme.error, const Color(0xFFB91C1C));

        final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
        expect(cardShape.side, BorderSide.none);
        expect(
          cardShape.borderRadius,
          BorderRadius.circular(CivicTokens.radiusCard),
        );

        expect(tokens.canvas, const Color(0xFFF8F9FA));
        expect(tokens.surface, const Color(0xFFFFFFFF));
        expect(tokens.surfaceElevated, const Color(0xFFFFFFFF));
        expect(tokens.surfaceNested, const Color(0xFFF3F5F7));
        expect(tokens.surfaceSubtle, const Color(0xFFE9ECEF));
        expect(tokens.inkPrimary, const Color(0xFF181A1B));
        expect(tokens.inkSecondary, const Color(0xFF525860));
        expect(tokens.brandPrimary, const Color(0xFF1E3A3A));
        expect(tokens.onBrandPrimary, const Color(0xFFFFFFFF));
        expect(tokens.accentOperational, const Color(0xFF8A5A19));
        expect(tokens.accentFill, const Color(0xFFD4A359));
        expect(tokens.onAccentFill, const Color(0xFF181A1B));
        expect(tokens.borderHairline, const Color(0xFFE2E6EA));
        expect(tokens.borderInteractive, const Color(0xFF687078));
        expect(tokens.dockBackground, const Color(0xFF181B1F));
        expect(tokens.dockActiveBackground, const Color(0xFFFFFFFF));
        expect(tokens.dockActiveForeground, const Color(0xFF181A1B));
        expect(tokens.dockInactiveForeground, const Color(0xFFC9CFD6));
        expect(tokens.statusVerified, const Color(0xFF047857));
        expect(tokens.statusVerifiedTint, const Color(0xFFECFDF5));
        expect(tokens.statusFlagged, const Color(0xFF92400E));
        expect(tokens.statusFlaggedTint, const Color(0xFFFEF3C7));
        expect(tokens.statusEmergency, const Color(0xFFB91C1C));
        expect(tokens.statusEmergencyText, const Color(0xFF991B1B));
        expect(tokens.statusEmergencyTint, const Color(0xFFFEE2E2));
        expect(tokens.statusPriority, const Color(0xFF1E3A3A));
        expect(tokens.statusPriorityTint, const Color(0xFFE6EFEF));
      },
    );

    test(
      'Dark Mode tokens match Warm Graphite & Deep Pine-Slate DESIGN.md Section 11',
      () {
        final theme = AppTheme.dark();
        final tokens = theme.extension<CivicTokens>()!;

        expect(theme.brightness, Brightness.dark);
        expect(theme.scaffoldBackgroundColor, const Color(0xFF111315));
        expect(theme.colorScheme.surface, const Color(0xFF181B1F));
        expect(
          theme.colorScheme.surfaceContainerHigh,
          const Color(0xFF21262D),
        );
        expect(theme.colorScheme.onSurface, const Color(0xFFF3F4F6));
        expect(theme.colorScheme.onSurfaceVariant, const Color(0xFFA0A6B1));
        expect(theme.colorScheme.primary, const Color(0xFFE8ECEF));
        expect(theme.colorScheme.onPrimary, const Color(0xFF111315));
        expect(theme.colorScheme.error, const Color(0xFFDC2626));

        final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
        expect(cardShape.side, BorderSide.none);

        expect(tokens.canvas, const Color(0xFF111315));
        expect(tokens.surface, const Color(0xFF181B1F));
        expect(tokens.surfaceElevated, const Color(0xFF21262D));
        expect(tokens.surfaceNested, const Color(0xFF21262D));
        expect(tokens.inkPrimary, const Color(0xFFF3F4F6));
        expect(tokens.inkSecondary, const Color(0xFFA0A6B1));
        expect(tokens.brandPrimary, const Color(0xFFE8ECEF));
        expect(tokens.onBrandPrimary, const Color(0xFF111315));
        expect(tokens.accentOperational, const Color(0xFFD4A857));
        expect(tokens.accentFill, const Color(0xFFC89B54));
        expect(tokens.onAccentFill, const Color(0xFF111315));
        expect(tokens.borderHairline, const Color(0xFF262C34));
        expect(tokens.borderInteractive, const Color(0xFF6E7681));
        expect(tokens.dockBackground, const Color(0xFF1F242B));
        expect(tokens.dockActiveBackground, const Color(0xFFE8ECEF));
        expect(tokens.dockActiveForeground, const Color(0xFF111315));
        expect(tokens.dockInactiveForeground, const Color(0xFFA0A6B1));
        expect(tokens.statusVerified, const Color(0xFF34D399));
        expect(tokens.statusVerifiedTint, const Color(0xFF0B2E26));
        expect(tokens.statusFlagged, const Color(0xFFFBBF24));
        expect(tokens.statusFlaggedTint, const Color(0xFF332207));
        expect(tokens.statusEmergency, const Color(0xFFDC2626));
        expect(tokens.statusEmergencyText, const Color(0xFFFCA5A5));
        expect(tokens.statusEmergencyTint, const Color(0xFF3B1219));
        expect(tokens.statusPriority, const Color(0xFFA7D3CE));
        expect(tokens.statusPriorityTint, const Color(0xFF192B2B));
      },
    );

    test(
      'Proportional radius hierarchy removes StadiumBorder from standard controls and chips',
      () {
        expect(CivicTokens.radiusChip, 10);
        expect(CivicTokens.radiusControl, 12);
        expect(CivicTokens.radiusBento, 16);
        expect(CivicTokens.radiusCard, 18);
        expect(CivicTokens.radiusSheet, 24);
        expect(CivicTokens.radiusFull, 999);

        final expectedControl = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
        );
        final expectedChip = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
        );

        for (final theme in <ThemeData>[AppTheme.light(), AppTheme.dark()]) {
          final tokens = theme.extension<CivicTokens>()!;
          expect(
            theme.filledButtonTheme.style?.shape?.resolve(const {}),
            expectedControl,
          );
          expect(
            theme.elevatedButtonTheme.style?.shape?.resolve(const {}),
            expectedControl,
          );
          expect(
            theme.outlinedButtonTheme.style?.shape?.resolve(const {}),
            expectedControl,
          );
          expect(
            theme.segmentedButtonTheme.style?.shape?.resolve(const {}),
            expectedControl,
          );
          expect(theme.chipTheme.shape, expectedChip);
          expect(
            theme.inputDecorationTheme.fillColor,
            theme.brightness == Brightness.light
                ? tokens.surfaceNested
                : tokens.surface,
          );
          final enabledBorder =
              theme.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
          expect(
            enabledBorder.borderRadius,
            BorderRadius.circular(CivicTokens.radiusControl),
          );
          expect(
            enabledBorder.borderSide,
            BorderSide(color: tokens.borderHairline, width: 1),
          );
        }
      },
    );

    test(
      'WCAG AA contrast (>= 4.5:1 text, >= 3.0:1 UI borders) holds for Light, Dark, and all 3 Ambient Hero moods',
      () {
        const light = CivicTokens.light;
        const dark = CivicTokens.dark;

        expect(_contrastRatio(light.inkPrimary, light.canvas), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.inkPrimary, light.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.inkSecondary, light.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.inkSecondary, light.surfaceNested), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.onBrandPrimary, light.brandPrimary), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.accentOperational, light.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.onAccentFill, light.accentFill), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.dockInactiveForeground, light.dockBackground), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.dockActiveForeground, light.dockActiveBackground), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.borderInteractive, light.surface), greaterThanOrEqualTo(3.0));
        expect(_contrastRatio(light.borderInteractive, light.canvas), greaterThanOrEqualTo(3.0));
        expect(_contrastRatio(light.statusVerified, light.statusVerifiedTint), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.statusFlagged, light.statusFlaggedTint), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.statusEmergencyText, light.statusEmergencyTint), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(light.statusPriority, light.statusPriorityTint), greaterThanOrEqualTo(4.5));

        expect(_contrastRatio(dark.inkPrimary, dark.canvas), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.inkPrimary, dark.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.inkSecondary, dark.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.inkSecondary, dark.surfaceElevated), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.onBrandPrimary, dark.brandPrimary), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.accentOperational, dark.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.onAccentFill, dark.accentFill), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.dockInactiveForeground, dark.dockBackground), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.dockActiveForeground, dark.dockActiveBackground), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.borderInteractive, dark.surface), greaterThanOrEqualTo(3.0));
        expect(_contrastRatio(dark.statusVerified, dark.statusVerifiedTint), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.statusFlagged, dark.statusFlaggedTint), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.statusEmergencyText, dark.statusEmergencyTint), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(dark.statusPriority, dark.statusPriorityTint), greaterThanOrEqualTo(4.5));

        for (final mood in V3HeroMood.values) {
          expect(
            _contrastRatio(
              V3AmbientHeroCard.primaryTextColorFor(mood),
              V3AmbientHeroCard.primarySurfaceColorFor(mood),
            ),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrastRatio(
              V3AmbientHeroCard.ctaForegroundFor(mood),
              V3AmbientHeroCard.ctaBackgroundFor(mood),
            ),
            greaterThanOrEqualTo(4.5),
          );
        }
      },
    );

    test(
      'Typography keeps Plus Jakarta Sans for UI and JetBrains Mono strictly for forensic helpers',
      () {
        final lightTheme = AppTheme.light();
        final textTheme = lightTheme.textTheme;
        final tokens = lightTheme.extension<CivicTokens>()!;

        expect(textTheme.headlineMedium?.fontFamily, AppTheme.sansFontFamily);
        expect(textTheme.titleLarge?.fontFamily, AppTheme.sansFontFamily);
        expect(textTheme.bodyLarge?.fontFamily, AppTheme.sansFontFamily);
        expect(textTheme.labelSmall?.fontFamily, AppTheme.sansFontFamily);
        expect(tokens.forensicMono.fontFamily, AppTheme.monoFontFamily);
        expect(tokens.forensicMono.fontSize, 12.5);
      },
    );

    test('CivicTokens supports copyWith and lerp smoothly', () {
      final copied = CivicTokens.light.copyWith(
        brandPrimary: AppColors.darkBrandPrimary,
        dockBackground: AppColors.darkDockBackground,
      );
      expect(copied.brandPrimary, AppColors.darkBrandPrimary);
      expect(copied.dockBackground, AppColors.darkDockBackground);
      expect(copied.canvas, CivicTokens.light.canvas);

      final mid = CivicTokens.light.lerp(CivicTokens.dark, 0.5);
      expect(
        mid.canvas,
        Color.lerp(CivicTokens.light.canvas, CivicTokens.dark.canvas, 0.5),
      );
      expect(
        mid.dockBackground,
        Color.lerp(
          CivicTokens.light.dockBackground,
          CivicTokens.dark.dockBackground,
          0.5,
        ),
      );
      expect(CivicTokens.light.lerp(null, 0.5), same(CivicTokens.light));
    });

    test(
      'OutlinedButtonTheme uses transparent background and 1 dp borderInteractive (>= 3:1 contrast) in Light and Dark',
      () {
        for (final theme in <ThemeData>[AppTheme.light(), AppTheme.dark()]) {
          final tokens = theme.extension<CivicTokens>()!;
          final style = theme.outlinedButtonTheme.style!;

          expect(
            style.backgroundColor?.resolve(const <WidgetState>{}),
            Colors.transparent,
          );
          expect(
            style.foregroundColor?.resolve(const <WidgetState>{}),
            tokens.inkPrimary,
          );
          expect(
            style.foregroundColor?.resolve(const <WidgetState>{
              WidgetState.disabled,
            }),
            tokens.inkSecondary,
          );
          expect(
            style.side?.resolve(const <WidgetState>{}),
            BorderSide(color: tokens.borderInteractive, width: 1),
          );
          expect(
            style.side?.resolve(const <WidgetState>{WidgetState.disabled}),
            BorderSide(color: tokens.borderHairline, width: 1),
          );
          expect(
            _contrastRatio(tokens.borderInteractive, tokens.surface),
            greaterThanOrEqualTo(3.0),
          );
          expect(
            _contrastRatio(tokens.inkPrimary, tokens.surface),
            greaterThanOrEqualTo(4.5),
          );
        }
      },
    );
  });

  group('V3AmbientHeroCard', () {
    for (final mode in <(String, ThemeData)>[
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'renders all 3 moods and invokes primary CTA in ${mode.$1} mode without overflow',
        (tester) async {
          await setNarrowPhoneSurface(tester);
          var skyTaps = 0;
          var nightTaps = 0;
          var sosTaps = 0;

          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    V3AmbientHeroCard(
                      mood: V3HeroMood.daytimeSky,
                      eyebrowLabel: '2 Wilayah Aktif <= 1 km',
                      eyebrowIcon: Icons.wb_sunny_outlined,
                      trailingBadgeLabel: 'Ronde 2 Jam',
                      title: 'Pantauan Wilayah Hari Ini',
                      subtitle: '94% ronde terpenuhi tanpa kendala.',
                      primaryActionLabel: 'Buka Tabel Audit Lengkap',
                      primaryActionIcon: Icons.arrow_forward_rounded,
                      onPrimaryAction: () => skyTaps++,
                    ),
                    const SizedBox(height: 16),
                    V3AmbientHeroCard(
                      mood: V3HeroMood.peakNightIndigoAmber,
                      eyebrowLabel: 'Ronde 01:00 - 01:59',
                      eyebrowIcon: Icons.nightlight_round,
                      trailingBadgeLabel: '1 Antrean Tersimpan',
                      title: '2 dari 4 Titik Selesai Kolektif',
                      subtitle: 'Terdekat: Pos 03 Jalan Kenanga (14 m)',
                      primaryActionLabel: 'Pindai Pos Terdekat · Pos 03',
                      primaryActionIcon: Icons.qr_code_scanner_rounded,
                      onPrimaryAction: () => nightTaps++,
                    ),
                    const SizedBox(height: 16),
                    V3AmbientHeroCard(
                      mood: V3HeroMood.activeSosCrimson,
                      eyebrowLabel: 'Darurat Aktif',
                      eyebrowIcon: Icons.warning_amber_rounded,
                      trailingBadgeLabel: '140 m',
                      title: 'Bantuan Keamanan · Blok C2',
                      subtitle: '2 petugas sedang menuju lokasi pelapor.',
                      primaryActionLabel: 'Buka Pelacak Darurat',
                      onPrimaryAction: () => sosTaps++,
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Pantauan Wilayah Hari Ini'), findsOneWidget);
          expect(find.text('2 dari 4 Titik Selesai Kolektif'), findsOneWidget);
          expect(find.text('Bantuan Keamanan · Blok C2'), findsOneWidget);

          await tester.tap(find.text('Buka Tabel Audit Lengkap'));
          await tester.ensureVisible(
            find.text('Pindai Pos Terdekat · Pos 03'),
          );
          await tester.tap(find.text('Pindai Pos Terdekat · Pos 03'));
          await tester.ensureVisible(find.text('Buka Pelacak Darurat'));
          await tester.tap(find.text('Buka Pelacak Darurat'));
          await tester.pump();

          expect(skyTaps, 1);
          expect(nightTaps, 1);
          expect(sosTaps, 1);
        },
      );
    }

    testWidgets('holds at 200% text scaling on 360dp narrow phone', (
      tester,
    ) async {
      await setNarrowPhoneSurface(tester);

      await tester.pumpWidget(
        wrapInTheme(
          theme: AppTheme.dark(),
          textScale: 2.0,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: V3AmbientHeroCard(
              mood: V3HeroMood.peakNightIndigoAmber,
              eyebrowLabel: 'Ronde Jam Rawan',
              trailingBadgeLabel: '1 Antrean',
              title: 'Ronde 01:00 Sedang Berlangsung',
              subtitle: '3 petugas bertugas hingga 07:00 WIB.',
              primaryActionLabel: 'Pindai Pos Terdekat',
              onPrimaryAction: () {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Pindai Pos Terdekat'), findsOneWidget);
    });
  });

  group('V3FloatingPillDock (Expanding Pill Dock)', () {
    for (final mode in <(String, ThemeData)>[
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'renders active label with icon-only inactive tabs (>= 48dp + semantics) and switches tabs in ${mode.$1} mode',
        (tester) async {
          await setNarrowPhoneSurface(tester);
          var selected = 0;

          expect(V3DockTab.values.last, V3DockTab.profil);
          expect(V3DockItem.defaults[3].label, 'Profil');

          final semanticsHandle = tester.ensureSemantics();
          try {
            await tester.pumpWidget(
              StatefulBuilder(
                builder: (context, setState) {
                  return wrapInTheme(
                    theme: mode.$2,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: V3FloatingPillDock(
                        selectedIndex: selected,
                        onDestinationSelected: (idx) =>
                            setState(() => selected = idx),
                      ),
                    ),
                  );
                },
              ),
            );

            expect(tester.takeException(), isNull);
            expect(find.text('Beranda'), findsOneWidget);
            expect(find.text('Peta'), findsNothing);
            expect(find.text('Jadwal'), findsNothing);
            expect(find.text('Profil'), findsNothing);

            for (final item in V3DockItem.defaults) {
              final tabFinder = find.byKey(
                ValueKey<String>('dock-tab-${item.tab.name}'),
              );
              expect(tabFinder, findsOneWidget);
              final size = tester.getSize(tabFinder);
              expect(size.width, greaterThanOrEqualTo(CivicTokens.minTapTarget));
              expect(size.height, greaterThanOrEqualTo(CivicTokens.minTapTarget));
              expect(find.byTooltip(item.label), findsOneWidget);
              expect(find.bySemanticsLabel(item.label), findsOneWidget);
            }

            final dockRect = tester.getRect(find.byType(V3FloatingPillDock));
            expect(dockRect.height, greaterThanOrEqualTo(60));

            await tester.tap(find.byKey(const ValueKey<String>('dock-tab-peta')));
            await tester.pumpAndSettle();
            expect(selected, 1);
            expect(find.text('Peta'), findsOneWidget);
            expect(find.text('Beranda'), findsNothing);

            await tester.tap(
              find.byKey(const ValueKey<String>('dock-tab-jadwal')),
            );
            await tester.pumpAndSettle();
            expect(selected, 2);
            expect(find.text('Jadwal'), findsOneWidget);
            expect(find.text('Peta'), findsNothing);

            await tester.tap(
              find.byKey(const ValueKey<String>('dock-tab-profil')),
            );
            await tester.pumpAndSettle();
            expect(selected, 3);
            expect(find.text('Profil'), findsOneWidget);
            expect(find.text('Jadwal'), findsNothing);

            await tester.tap(
              find.byKey(const ValueKey<String>('dock-tab-beranda')),
            );
            await tester.pumpAndSettle();
            expect(selected, 0);
            expect(find.text('Beranda'), findsOneWidget);
            expect(find.text('Profil'), findsNothing);
          } finally {
            semanticsHandle.dispose();
          }
        },
      );
    }

    testWidgets('holds at 200% text scaling on 360dp narrow width', (
      tester,
    ) async {
      await setNarrowPhoneSurface(tester);

      await tester.pumpWidget(
        wrapInTheme(
          theme: AppTheme.light(),
          textScale: 2.0,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: V3FloatingPillDock(
              selectedIndex: 0,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Beranda'), findsOneWidget);
    });
  });

  group('V3BentoMetricTile & V3RoundBarChart', () {
    for (final mode in <(String, ThemeData)>[
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'renders 2-column Bento tiles and minimalist round bar chart in ${mode.$1} mode',
        (tester) async {
          await setNarrowPhoneSurface(tester);
          var tileTaps = 0;

          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: V3BentoMetricTile(
                            value: '4/4',
                            label: 'Ronde 00:00 Aman',
                            subtitle: 'Semua titik diperiksa',
                            onTap: () => tileTaps++,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: V3BentoMetricTile(
                            value: '1',
                            label: 'Rumah Blok B4',
                            subtitle: '22 m · Tanpa QR',
                            statusBadge: StatusBadge.custom(
                              label: 'Prioritas Mudik',
                              icon: Icons.home_outlined,
                              tone: StatusTone.priority,
                              compact: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const V3RoundBarChart(
                      buckets: [
                        V3RoundBarBucket(label: '22:00', complianceRatio: 1.0),
                        V3RoundBarBucket(
                          label: '00:00',
                          complianceRatio: 1.0,
                          isPeakNight: true,
                        ),
                        V3RoundBarBucket(
                          label: '01:00',
                          complianceRatio: 0.75,
                          isActive: true,
                          isPeakNight: true,
                        ),
                        V3RoundBarBucket(
                          label: '02:00',
                          complianceRatio: 1.0,
                          isPeakNight: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('4/4'), findsOneWidget);
          expect(find.text('Ronde 00:00 Aman'), findsOneWidget);
          expect(find.text('Prioritas Mudik'), findsOneWidget);
          expect(find.text('Kepatuhan per Ronde'), findsOneWidget);
          expect(find.text('01:00'), findsOneWidget);
          expect(find.byType(CustomPaint), findsWidgets);

          await tester.tap(find.text('Ronde 00:00 Aman'));
          await tester.pump();
          expect(tileTaps, 1);
        },
      );
    }

    testWidgets('V3RoundBarChart shows honest empty state when buckets empty', (
      tester,
    ) async {
      await setNarrowPhoneSurface(tester);

      await tester.pumpWidget(
        wrapInTheme(
          theme: AppTheme.dark(),
          child: const Padding(
            padding: EdgeInsets.all(20),
            child: V3RoundBarChart(buckets: []),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        find.text('Belum ada data kepatuhan ronde pada periode ini.'),
        findsOneWidget,
      );
    });
  });

  group('StatusBadge', () {
    for (final mode in <(String, ThemeData)>[
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'renders all operational statuses and priority tone in ${mode.$1} mode without overflow',
        (tester) async {
          await setNarrowPhoneSurface(tester);

          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StatusBadge(status: OperationalStatus.autoVerified),
                    StatusBadge(status: OperationalStatus.manualApproved),
                    StatusBadge(status: OperationalStatus.flaggedReview),
                    StatusBadge(status: OperationalStatus.autoRejected),
                    StatusBadge(status: OperationalStatus.manualRejected),
                    StatusBadge(status: OperationalStatus.offlinePending),
                    StatusBadge.custom(
                      label: 'Prioritas Mudik',
                      icon: Icons.home_outlined,
                      tone: StatusTone.priority,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Terverifikasi'), findsOneWidget);
          expect(find.text('Disetujui Admin'), findsOneWidget);
          expect(find.text('Perlu Tinjauan'), findsOneWidget);
          expect(find.text('Ditolak Otomatis'), findsOneWidget);
          expect(find.text('Ditolak Admin'), findsOneWidget);
          expect(find.text('Menunggu Sinkronisasi'), findsOneWidget);
          expect(find.text('Prioritas Mudik'), findsOneWidget);
          expect(find.byType(Icon), findsNWidgets(7));

          for (final status in OperationalStatus.values) {
            final badge = StatusBadge(status: status);
            expect(badge.label.contains('\u2014'), isFalse);
          }
        },
      );
    }

    testWidgets('holds at 200% text scaling on 360dp phone width', (
      tester,
    ) async {
      await setNarrowPhoneSurface(tester);

      await tester.pumpWidget(
        wrapInTheme(
          theme: AppTheme.dark(),
          textScale: 2.0,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusBadge(status: OperationalStatus.offlinePending),
                SizedBox(height: 8),
                StatusBadge(status: OperationalStatus.flaggedReview),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Menunggu Sinkronisasi'), findsOneWidget);
    });
  });

  group('StateViews', () {
    for (final mode in <(String, ThemeData)>[
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'Loading, Empty, and Error views render borderless and invoke real actions in ${mode.$1} mode',
        (tester) async {
          await setNarrowPhoneSurface(tester);
          var emptyActionCalls = 0;
          var retryCalls = 0;

          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: const LoadingStateView(
                message: 'Memuat jadwal patroli minggu ini...',
                detail: 'Mengambil data shift aktif wilayah.',
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(
            find.text('Memuat jadwal patroli minggu ini...'),
            findsOneWidget,
          );

          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: EmptyStateView(
                title: 'Belum ada titik patroli',
                description:
                    'Tambahkan pos pertama di peta untuk mencetak kode QR.',
                icon: Icons.add_location_alt_outlined,
                actionLabel: 'Tambah Pos Patroli',
                onAction: () => emptyActionCalls++,
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Tambah Pos Patroli'));
          await tester.pump();
          expect(emptyActionCalls, 1);

          // Technical error codes stay hidden by default to avoid developer jargon on user UI.
          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: ErrorStateView.fromFailure(
                const NetworkFailure(
                  message: 'Gagal memuat data wilayah karena koneksi terputus.',
                  code: 'NETWORK_OFFLINE',
                ),
                onRetry: () => retryCalls++,
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(
            find.text('Gagal memuat data wilayah karena koneksi terputus.'),
            findsOneWidget,
          );
          expect(find.textContaining('NETWORK_OFFLINE'), findsNothing);

          await tester.tap(find.text('Coba Lagi'));
          await tester.pump();
          expect(retryCalls, 1);
        },
      );
    }

    testWidgets(
      'ErrorStateView displays optional technical code when opted in',
      (tester) async {
        await setNarrowPhoneSurface(tester);

        await tester.pumpWidget(
          wrapInTheme(
            theme: AppTheme.light(),
            child: ErrorStateView.fromFailure(
              const NetworkFailure(
                message: 'Koneksi ke server terputus.',
                code: 'NETWORK_OFFLINE',
              ),
              showTechnicalCode: true,
            ),
          ),
        );

        expect(find.text('Referensi: NETWORK_OFFLINE'), findsOneWidget);
        final codeText = tester.widget<Text>(
          find.text('Referensi: NETWORK_OFFLINE'),
        );
        expect(codeText.style?.fontFamily, AppTheme.monoFontFamily);
      },
    );
  });

  group('ForensicStrip', () {
    const sampleHash =
        'a3f9c1209b4e8d71c6f20a145d3c8e7f9012a4b6c8d0e2f4a6b8c0d2e4f68b4d';

    for (final mode in <(String, ThemeData)>[
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'renders wrap and table forensic layouts in ${mode.$1} mode with natural Indonesian labels',
        (tester) async {
          await setNarrowPhoneSurface(tester);

          await tester.pumpWidget(
            wrapInTheme(
              theme: mode.$2,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ForensicStrip.metadata(
                      title: 'Ringkasan Bukti Patroli',
                      latitude: -7.282514,
                      longitude: 112.795481,
                      timestampLabel: '22:34:09 WIB',
                      distanceMeters: 14.2,
                      accuracyMeters: 12.0,
                      isMocked: false,
                      sha256Hash: sampleHash,
                      layout: ForensicStripLayout.wrap,
                    ),
                    const SizedBox(height: 16),
                    ForensicStrip.metadata(
                      title: 'Tabel Audit Forensik',
                      latitude: -7.282514,
                      longitude: 112.795481,
                      timestampLabel: '22:34:09 WIB',
                      distanceMeters: 42.6,
                      accuracyMeters: 41.5,
                      isMocked: true,
                      sha256Hash: sampleHash,
                      layout: ForensicStripLayout.table,
                    ),
                  ],
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(find.text('-7.28251, 112.79548'), findsNWidgets(2));
          expect(find.text('22:34:09 WIB'), findsNWidgets(2));
          expect(find.text('14.2 m'), findsOneWidget);
          expect(find.text('Lokasi Asli'), findsOneWidget);
          expect(find.text('Lokasi Palsu Terdeteksi'), findsOneWidget);
          expect(find.text('a3f9c120...f68b4d'), findsOneWidget);
          expect(find.text(sampleHash), findsOneWidget);

          final coordWidget = tester.widget<Text>(
            find.text('-7.28251, 112.79548').first,
          );
          expect(coordWidget.style?.fontFamily, AppTheme.monoFontFamily);
        },
      );
    }
  });

  group('RondaApp shell and ThemeMode switching', () {
    testWidgets(
      'defaults to ThemeMode.system and switches between Light and Dark interactively',
      (tester) async {
        await setNarrowPhoneSurface(tester);

        await tester.pumpWidget(const ProviderScope(child: RondaApp()));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('RondaDigital'), findsOneWidget);

        final initialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(initialApp.locale, const Locale('id', 'ID'));
        expect(initialApp.themeMode, ThemeMode.system);

        await tester.tap(find.text('Gelap'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );

        await tester.tap(find.text('Terang'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.light,
        );
      },
    );

    testWidgets('displays startupFailure using ErrorStateView without jargon', (
      tester,
    ) async {
      await setNarrowPhoneSurface(tester);

      await tester.pumpWidget(
        const ProviderScope(
          child: RondaApp(
            startupFailure: ConfigurationFailure(
              message: 'Konfigurasi lingkungan aplikasi belum lengkap.',
              code: 'ENV_MISSING',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('Konfigurasi lingkungan aplikasi belum lengkap.'),
        findsOneWidget,
      );
      expect(find.textContaining('ENV_MISSING'), findsNothing);
    });

    testWidgets('supports MaterialApp.router when routerConfig is supplied', (
      tester,
    ) async {
      await setNarrowPhoneSurface(tester);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: Center(child: Text('Halaman Router Aktif')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: RondaApp(
            routerConfig: router,
            themeModeOverride: ThemeMode.dark,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Halaman Router Aktif'), findsOneWidget);
    });

    testWidgets(
      'installs CivicScrollBehavior with ClampingScrollPhysics and zero StretchingOverscrollIndicator across all constructors',
      (tester) async {
        await setNarrowPhoneSurface(tester);

        // 1. startupFailure constructor
        await tester.pumpWidget(
          const ProviderScope(
            child: RondaApp(
              startupFailure: ConfigurationFailure(
                message: 'Konfigurasi belum lengkap.',
                code: 'ENV_MISSING',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).scrollBehavior,
          isA<CivicScrollBehavior>(),
        );

        // 2. routerConfig constructor
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('Router Scroll')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(child: RondaApp(routerConfig: router)),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).scrollBehavior,
          isA<CivicScrollBehavior>(),
        );

        // 3. home constructor + overscroll verification on Android
        await tester.pumpWidget(
          ProviderScope(
            child: RondaApp(
              home: Scaffold(
                body: ListView.builder(
                  itemCount: 30,
                  itemBuilder: (_, i) => ListTile(title: Text('Baris $i')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listElement = tester.element(find.byType(ListView));
        final scrollBehavior = ScrollConfiguration.of(listElement);
        expect(scrollBehavior, isA<CivicScrollBehavior>());
        expect(
          scrollBehavior.getScrollPhysics(listElement),
          isA<ClampingScrollPhysics>(),
        );

        await tester.drag(find.byType(ListView), const Offset(0, 300));
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(StretchingOverscrollIndicator), findsNothing);
        expect(find.byType(GlowingOverscrollIndicator), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
