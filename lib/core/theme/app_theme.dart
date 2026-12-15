import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const Color navyBlue = Color(0xFF192653);
  static const Color deepNavy = Color(0xFF001047);
  static const Color primaryColor = Color(0xFF1D4ED8);
  static const Color buttonColor = Color(0xFF192653);
  static const Color backgroundColor = Color(0xFFEFF6FF);
  static const Color cardColor = Color(0xFFFFFFFF);
  static const Color cardLightBlue = Color(0xFFD4E4FC);
  static const Color cardSoftBlue = Color(0xFFEDF5FF);
  static const Color cardMutedBlue = Color(0xFFDAE3F1);
  static const Color completedGreenBg = Color(0xFFC8F0E2);
  static const Color completedGreenText = Color(0xFF246026);
  static const Color pendingYellowBg = Color(0xFFF5F0C8);
  static const Color pendingYellowText = Color(0xFFB5A83A);
  static const Color errorRed = Color(0xFFDC2626);
  static const Color errorBg = Color(0xFFFEE2E2);

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    primaryColor: primaryColor,
    scaffoldBackgroundColor: backgroundColor,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      primary: primaryColor,
      secondary: navyBlue,
      surface: cardColor,
      error: errorRed,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: navyBlue,
      foregroundColor: Colors.white,
      iconTheme: IconThemeData(color: Colors.white),
      actionsIconTheme: IconThemeData(color: Colors.white),
      centerTitle: true,
      elevation: 0,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    ),
    cardTheme: CardThemeData(
      color: cardColor,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: navyBlue,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: navyBlue,
      foregroundColor: Colors.white,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primaryColor, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: errorRed),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}
