import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:anyvids/core/settings/settings.dart';

/// Accent presets. Keys are stable so persisted prefs survive list edits.
class AccentChoice {
  const AccentChoice(this.key, this.name, this.color);
  final String key;
  final String name;
  final Color color;
}

/// Cinema-player accents: readable on near-black ink, never neon.
const List<AccentChoice> kAccentChoices = [
  AccentChoice('ember', 'Ember', Color(0xFFE25B2A)),
  AccentChoice('teal', 'Teal', Color(0xFF2A9D8F)),
  AccentChoice('indigo', 'Indigo', Color(0xFF6750A4)),
  AccentChoice('blue', 'Blue', Color(0xFF3B82F6)),
  AccentChoice('green', 'Green', Color(0xFF2E7D32)),
  AccentChoice('red', 'Red', Color(0xFFD32F2F)),
];

Color accentFromArgb(int argb) {
  for (final c in kAccentChoices) {
    if (c.color.toARGB32() == argb) return c.color;
  }
  return kAccentChoices.first.color;
}

abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppType {
  static TextTheme textTheme(ColorScheme scheme) {
    final base = Typography.material2021(platform: TargetPlatform.android)
        .black
        .apply(
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        );
    return base.copyWith(
      titleLarge: base.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: scheme.onSurface,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: scheme.onSurface,
      ),
      bodyLarge: base.bodyLarge?.copyWith(height: 1.35, color: scheme.onSurface),
      bodyMedium:
          base.bodyMedium?.copyWith(height: 1.35, color: scheme.onSurface),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
        color: scheme.onSurface,
      ),
      labelSmall: base.labelSmall?.copyWith(
        letterSpacing: 0,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}

ThemeData buildTheme(Brightness brightness, Color accent) {
  final isDark = brightness == Brightness.dark;
  final ink = isDark ? const Color(0xFF0C0D0F) : const Color(0xFFF6F4F0);
  final surface = isDark ? const Color(0xFF141518) : const Color(0xFFFFFFFF);
  final surfaceHigh =
      isDark ? const Color(0xFF1C1E22) : const Color(0xFFF0EEE9);
  final surfaceHighest =
      isDark ? const Color(0xFF26282D) : const Color(0xFFE6E3DC);

  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
    surface: surface,
    onSurface: isDark ? const Color(0xFFECEAE6) : const Color(0xFF1A1814),
  ).copyWith(
    surfaceContainerLowest: ink,
    surfaceContainerLow: surface,
    surfaceContainer: surfaceHigh,
    surfaceContainerHigh: surfaceHighest,
    surfaceContainerHighest: surfaceHighest,
    outline: isDark ? const Color(0xFF3A3D44) : const Color(0xFFC9C4BA),
    outlineVariant: isDark ? const Color(0xFF2A2C32) : const Color(0xFFDDD8CF),
  );

  final text = AppType.textTheme(scheme);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: ink,
    canvasColor: surface,
    dividerColor: scheme.outlineVariant,
    appBarTheme: AppBarTheme(
      backgroundColor: ink,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      systemOverlayStyle:
          isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      elevation: 0,
      height: 64,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return text.labelSmall?.copyWith(
          color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
          size: 24,
        );
      }),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant, width: 0.5),
      ),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: surfaceHighest,
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surfaceHighest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.outlineVariant,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.primary,
      inactiveTrackColor: scheme.outlineVariant,
      thumbColor: scheme.primary,
      overlayColor: scheme.primary.withValues(alpha: 0.12),
    ),
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
}
