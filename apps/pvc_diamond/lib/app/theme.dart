import 'package:flutter/material.dart';

/// Shared palette. Workshop-calm teal with a warm amber for warnings.
abstract final class Palette {
  static const primary = Color(0xff0f5c66);
  static const primaryDark = Color(0xff0a3f46);
  static const primarySoft = Color(0xffe3f0f1);
  static const background = Color(0xfff4f5f3);
  static const surface = Colors.white;
  static const border = Color(0xffe1e5e3);
  static const muted = Color(0xff66706f);
  static const ink = Color(0xff1b2a2d);
  static const warning = Color(0xffb26a00);
  static const warningSoft = Color(0xfffff3dc);
  static const danger = Color(0xffb3261e);
  static const dangerSoft = Color(0xfffdecea);
  static const glass = Color(0xffcfe7ec);
  static const profile = Color(0xfff9faf9);
  static const selection = Color(0xffe39b1b);
}

const appFontFamily = 'Tajawal';

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.primary,
    primary: Palette.primary,
    surface: Palette.surface,
    error: Palette.danger,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: appFontFamily,
    scaffoldBackgroundColor: Palette.background,
  );
  final text = base.textTheme.apply(
    bodyColor: Palette.ink,
    displayColor: Palette.ink,
  );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  return base.copyWith(
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: text.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 15, height: 1.5),
      bodySmall: text.bodySmall?.copyWith(color: Palette.muted, height: 1.4),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.surface,
      foregroundColor: Palette.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: Palette.border)),
    ),
    cardTheme: CardThemeData(
      color: Palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Palette.border),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Palette.border, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xfff7f8f7),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Palette.primary, width: 1.6),
      ),
      suffixStyle: const TextStyle(color: Palette.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 42),
        shape: rounded,
        side: const BorderSide(color: Palette.border),
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: Palette.primary,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: Palette.border),
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: const BorderSide(color: Palette.border),
      shape: rounded,
      labelStyle: const TextStyle(
        fontFamily: appFontFamily,
        fontSize: 14,
        color: Palette.ink,
      ),
    ),
  );
}
