import 'package:flutter/material.dart';

class MercatoColors {
  static const Color bgDark = Color(0xFF0A0E17);
  static const Color bgCard = Color(0xFF121926);
  static const Color bgElevated = Color(0xFF1A2336);
  static const Color gold = Color(0xFFE8B949);
  static const Color goldDark = Color(0xFFB38424);
  static const Color pitchGreen = Color(0xFF15803D);
  static const Color pitchBright = Color(0xFF22C55E);
  static const Color danger = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color borderSubtle = Color(0xFF26324A);
}

class MercatoTheme {
  static ThemeData build() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: MercatoColors.bgDark,
      colorScheme: const ColorScheme.dark(
        primary: MercatoColors.gold,
        secondary: MercatoColors.pitchBright,
        surface: MercatoColors.bgCard,
        error: MercatoColors.danger,
      ),
      textTheme: base.textTheme.apply(
        fontFamily: 'Cairo',
        bodyColor: MercatoColors.textPrimary,
        displayColor: MercatoColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: MercatoColors.textPrimary,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return MercatoColors.gold;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(MercatoColors.bgDark),
        side: const BorderSide(color: MercatoColors.gold, width: 1.8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
    );
  }
}
