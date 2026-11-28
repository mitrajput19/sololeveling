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

  /// Text on danger / gold fills (>= 4.5:1).
  static const onDanger = background;
  static const onGold = background;
  static const textPrimary = Color(0xFFE6F1FF);
  static const textSecondary = Color(0xFFB4C6DE);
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

  static TextStyle _style(
    bool useGoogleFonts,
    TextStyle Function({TextStyle? textStyle}) font,
    TextStyle base,
  ) => useGoogleFonts ? font(textStyle: base) : base;

  static TextStyle display({bool useGoogleFonts = true}) => _style(
    useGoogleFonts,
    GoogleFonts.rajdhani,
    const TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: 2,
      color: AriseColors.textPrimary,
    ),
  );

  static TextStyle body({bool useGoogleFonts = true}) => _style(
    useGoogleFonts,
    GoogleFonts.inter,
    const TextStyle(fontSize: 16, height: 1.5, color: AriseColors.textPrimary),
  );

  static TextStyle system({bool useGoogleFonts = true}) => _style(
    useGoogleFonts,
    GoogleFonts.jetBrainsMono,
    const TextStyle(fontSize: 14, height: 1.5, color: AriseColors.accent),
  );
}

ThemeData ariseTheme({bool useGoogleFonts = true}) {
  final scheme =
      ColorScheme.fromSeed(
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
    // Transparent: AriseBackground paints behind every screen.
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Color(0xF00A1020)),
    textTheme: TextTheme(
      headlineMedium: AriseType.display(useGoogleFonts: useGoogleFonts),
      bodyLarge: AriseType.body(useGoogleFonts: useGoogleFonts),
      bodyMedium: AriseType.body(
        useGoogleFonts: useGoogleFonts,
      ).copyWith(fontSize: 14),
      labelLarge: AriseType.system(useGoogleFonts: useGoogleFonts),
    ),
    // labelLarge is accent-coloured; buttons set their foreground explicitly
    // so text stays >= 4.5:1 on the button fill (background on accent ~6:1).
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AriseColors.accent,
        foregroundColor: AriseColors.background,
        disabledBackgroundColor: AriseColors.panelFill,
        disabledForegroundColor: AriseColors.textSecondary,
        minimumSize: const Size(44, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AriseRadius.sharp),
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AriseColors.accent,
        foregroundColor: AriseColors.background,
        minimumSize: const Size(44, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AriseColors.textPrimary,
        side: const BorderSide(color: AriseColors.accent),
        minimumSize: const Size(44, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AriseRadius.sharp),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AriseColors.textPrimary,
        minimumSize: const Size(44, 48),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Color(0xB30B1030),
      indicatorColor: AriseColors.accentGlow,
    ),
  );
}
