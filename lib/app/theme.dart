import 'package:flutter/material.dart';

import 'package:anyvids/core/settings/settings.dart';

/// Accent presets offered in Settings. Keys are stable so persisted prefs
/// survive list edits.
class AccentChoice {
  const AccentChoice(this.key, this.name, this.color);
  final String key;
  final String name;
  final Color color;
}

const List<AccentChoice> kAccentChoices = [
  AccentChoice('indigo', 'Indigo', Color(0xFF6750A4)),
  AccentChoice('teal', 'Teal', Color(0xFF00897B)),
  AccentChoice('red', 'Red', Color(0xFFD32F2F)),
  AccentChoice('blue', 'Blue', Color(0xFF1976D2)),
  AccentChoice('green', 'Green', Color(0xFF2E7D32)),
];

Color accentFromArgb(int argb) {
  for (final c in kAccentChoices) {
    if (c.color.toARGB32() == argb) return c.color;
  }
  // Unknown persisted value: fall back to default.
  return kAccentChoices.first.color;
}

ThemeData buildTheme(Brightness brightness, Color accent) {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
        brightness == Brightness.dark ? const Color(0xFF101014) : null,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
