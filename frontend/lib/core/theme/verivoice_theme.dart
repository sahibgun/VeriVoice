import 'package:flutter/material.dart';

class VeriVoiceColors {
  static const primary = Color(0xFF1F108E);
  static const primaryContainer = Color(0xFF3730A3);
  static const primaryHover = Color(0xFF3F37BB);
  static const primaryFixed = Color(0xFFE2DFFF);
  static const onPrimary = Color(0xFFFFFFFF);
  static const onPrimaryFixed = Color(0xFF0F0069);

  static const secondary = Color(0xFF565E74);
  static const secondaryContainer = Color(0xFFDAE2FD);
  static const onSecondaryContainer = Color(0xFF5C647A);

  static const tertiary = Color(0xFF002B63);
  static const tertiaryContainer = Color(0xFF00408E);
  static const tertiaryFixed = Color(0xFFD8E2FF);
  static const onTertiaryFixed = Color(0xFF001A42);

  static const surface = Color(0xFFF8F9FF);
  static const surfaceLowest = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFEFF4FF);
  static const surfaceContainer = Color(0xFFE5EEFF);
  static const surfaceHigh = Color(0xFFDCE9FF);
  static const surfaceHighest = Color(0xFFD3E4FE);

  static const onSurface = Color(0xFF0B1C30);
  static const onSurfaceVariant = Color(0xFF464553);
  static const outline = Color(0xFF777584);
  static const outlineVariant = Color(0xFFC8C4D5);

  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);

  static const emerald50 = Color(0xFFECFDF5);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const emerald900 = Color(0xFF064E3B);

  static const amber50 = Color(0xFFFFFBEB);
  static const amber100 = Color(0xFFFEF3C7);
  static const amber600 = Color(0xFFD97706);
  static const amber800 = Color(0xFF92400E);
  static const amber950 = Color(0xFF451A03);

  static const rose50 = Color(0xFFFFF1F2);
  static const rose100 = Color(0xFFFFE4E6);
  static const rose600 = Color(0xFFE11D48);
  static const rose700 = Color(0xFFBE123C);
  static const rose900 = Color(0xFF881337);
}

ThemeData buildVeriVoiceTheme() {
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: VeriVoiceColors.surface,
    colorScheme: const ColorScheme.light(
      primary: VeriVoiceColors.primaryContainer,
      onPrimary: VeriVoiceColors.onPrimary,
      primaryContainer: VeriVoiceColors.primaryFixed,
      onPrimaryContainer: VeriVoiceColors.onPrimaryFixed,
      secondary: VeriVoiceColors.secondary,
      onSecondary: Colors.white,
      secondaryContainer: VeriVoiceColors.secondaryContainer,
      onSecondaryContainer: VeriVoiceColors.onSecondaryContainer,
      tertiary: VeriVoiceColors.tertiary,
      surface: VeriVoiceColors.surface,
      onSurface: VeriVoiceColors.onSurface,
      onSurfaceVariant: VeriVoiceColors.onSurfaceVariant,
      outline: VeriVoiceColors.outline,
      outlineVariant: VeriVoiceColors.outlineVariant,
      error: VeriVoiceColors.error,
      onError: Colors.white,
      errorContainer: VeriVoiceColors.errorContainer,
      onErrorContainer: VeriVoiceColors.onErrorContainer,
    ),
    cardTheme: CardThemeData(
      color: VeriVoiceColors.surfaceLowest,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: VeriVoiceColors.surfaceLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: VeriVoiceColors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: VeriVoiceColors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(
          color: VeriVoiceColors.primaryContainer,
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: VeriVoiceColors.primaryContainer,
        foregroundColor: VeriVoiceColors.onPrimary,
        minimumSize: const Size(48, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}

const TextStyle monoCodeStyle = TextStyle(
  fontFamily: 'JetBrains Mono',
  fontSize: 12,
  fontWeight: FontWeight.w500,
);
