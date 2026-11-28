import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens for the ARISE holographic "System" HUD.
/// Choices (ui-ux-pro-max, dark HUD): near-black blue base, cyan/blue
/// translucent panels, electric blue glow, red = penalty, gold = level-up.
/// Fonts: Rajdhani (display), Inter (body), JetBrains Mono (system text).
class AriseColors {
  AriseColors._();
  static const background = Color(0xFF05070D);
  static const panelFill = Color(0x1A2BB5FF); // cyan/blue ~10%
  static const accent = Color(0xFF3D8BFF); // electric blue
  static const accentGlow = Color(0x663D8BFF);
  static const danger = Color(0xFFFF4D5E);
  static const gold = Color(0xFFFFC857);
  static const textPrimary = Color(0xFFE6F1FF);
  static const textSecondary = Color(0xFF93A8C4);
}

class AriseSpace {
  AriseSpace._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
}

class AriseRadius {
  AriseRadius._();
  static const double sharp = 4;
}

class AriseType {
  AriseType._();

  /// Set false in tests to avoid google_fonts lookups.
  static bool useGoogleFonts = true;

  static TextStyle _style(
    TextStyle Function({TextStyle? textStyle}) font,
    TextStyle base,
  ) =>
      useGoogleFonts ? font(textStyle: base) : base;

  static TextStyle get display => _style(
        GoogleFonts.rajdhani,
        const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
          color: AriseColors.textPrimary,
        ),
      );

  static TextStyle get body => _style(
        GoogleFonts.inter,
        const TextStyle(
          fontSize: 16,
          height: 1.5,
          color: AriseColors.textPrimary,
        ),
      );

  static TextStyle get system => _style(
        GoogleFonts.jetBrainsMono,
        const TextStyle(
          fontSize: 14,
          height: 1.5,
          color: AriseColors.accent,
        ),
      );
}

ThemeData ariseTheme({bool useGoogleFonts = true}) {
  AriseType.useGoogleFonts = useGoogleFonts;
  final scheme = ColorScheme.fromSeed(
    seedColor: AriseColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    surface: AriseColors.background,
    primary: AriseColors.accent,
    error: AriseColors.danger,
    tertiary: AriseColors.gold,
    onSurface: AriseColors.textPrimary,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AriseColors.background,
    textTheme: TextTheme(
      headlineMedium: AriseType.display,
      bodyLarge: AriseType.body,
      bodyMedium: AriseType.body.copyWith(fontSize: 14),
      labelLarge: AriseType.system,
    ),
  );
}
