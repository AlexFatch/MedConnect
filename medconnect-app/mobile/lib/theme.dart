import 'package:flutter/material.dart';
import 'glass.dart';

class BrandColors {
  static const black = Color(0xFF0D0D0D);
  static const lime = Color(0xFF84CC16);
  static const limeBright = Color(0xFFA3E635);
  static const orange = Color(0xFFF97316);
  static const card = Colors.white; // light fills and text on black

  static bool dark = true; // set by buildMedConnectTheme
  static Color _pick(int d, int l) => Color(dark ? d : l);
  static Color get surface => _pick(0xFF0D0D0D, 0xFFF7F8F5);
  static Color get panel => _pick(0xFF1A1C18, 0xFFFFFFFF);
  static Color get ink => _pick(0xFFF5F7F0, 0xFF0D0D0D);
  static Color get textMuted => _pick(0xFF9CA3AF, 0xFF6B7280);
  static Color get border => _pick(0xFF30332B, 0xFFE5E7EB);
  static Color get accentText => _pick(0xFFA3E635, 0xFF4D7C0F);
}

ThemeData buildMedConnectTheme(bool dark) {
  BrandColors.dark = dark;
  final brightness = dark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(
          seedColor: BrandColors.lime, brightness: brightness)
      .copyWith(
    primary: BrandColors.lime,
    onPrimary: BrandColors.black,
    secondary: BrandColors.limeBright,
    onSecondary: BrandColors.black,
    tertiary: BrandColors.orange,
    surface: BrandColors.panel,
    onSurface: BrandColors.ink,
  );
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: w));
  final shape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const pad = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: GlassTransitions(),
      TargetPlatform.iOS: GlassTransitions(),
    }),
    appBarTheme: const AppBarTheme(
        backgroundColor: BrandColors.black,
        foregroundColor: BrandColors.card,
        elevation: 0,
        centerTitle: false),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            backgroundColor: BrandColors.lime,
            foregroundColor: BrandColors.black,
            textStyle:
                const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            padding: pad,
            shape: shape)),
    textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(foregroundColor: BrandColors.accentText)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: BrandColors.ink,
            side: BorderSide(color: BrandColors.textMuted),
            padding: pad,
            shape: shape)),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BrandColors.panel,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: field(BrandColors.border),
        enabledBorder: field(BrandColors.border),
        focusedBorder: field(BrandColors.lime, 2)),
    cardTheme: CardTheme(
        color: BrandColors.panel.withOpacity(0.85),
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: BrandColors.border))),
  );
}
