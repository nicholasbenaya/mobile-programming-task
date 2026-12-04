import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Manages the active System, Light, or Dark theme preference for RondaDigital.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setThemeMode(ThemeMode mode) {
    state = mode;
  }

  /// Cycles explicitly between Light and Dark when triggered from a quick toggle.
  void toggleLightDark(Brightness currentPlatformBrightness) {
    final effectiveDark = switch (state) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system => currentPlatformBrightness == Brightness.dark,
    };
    state = effectiveDark ? ThemeMode.light : ThemeMode.dark;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
