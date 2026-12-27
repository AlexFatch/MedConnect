import 'package:flutter/material.dart';
import 'glass.dart';

class BrandColors {
  static const black = Color(0xFF0D0D0D);
  static const lime = Color(0xFF84CC16);
  static const limeBright = Color(0xFFA3E635);
  static const orange = Color(0xFFF97316);
  static const surface = Color(0xFFF7F8F5);
  static const card = Colors.white;
  static const textMuted = Color(0xFF6B7280);
  static const border = Color(0xFFE5E7EB);
}

ThemeData buildMedConnectTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.lime,
  ).copyWith(
    primary: BrandColors.black,
    onPrimary: Colors.white,
    secondary: BrandColors.lime,
    onSecondary: BrandColors.black,
    tertiary: BrandColors.orange,
    onTertiary: Colors.white,
    surface: BrandColors.surface,
    onSurface: BrandColors.black,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: GlassTransitions(),
        TargetPlatform.iOS: GlassTransitions(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: BrandColors.black,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BrandColors.lime,
        foregroundColor: BrandColors.black,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BrandColors.black,
        side: const BorderSide(color: BrandColors.black, width: 1.4),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BrandColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BrandColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BrandColors.lime, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: BrandColors.lime.withOpacity(0.25),
      iconTheme: MaterialStateProperty.resolveWith((states) {
        final selected = states.contains(MaterialState.selected);
        return IconThemeData(
          color: selected ? BrandColors.black : BrandColors.textMuted,
        );
      }),
      labelTextStyle: MaterialStateProperty.resolveWith((states) {
        final selected = states.contains(MaterialState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? BrandColors.black : BrandColors.textMuted,
        );
      }),
    ),
    cardTheme: CardTheme(
      color: Colors.white.withOpacity(0.68),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Colors.white, width: 1.2),
      ),
    ),
  );
}
