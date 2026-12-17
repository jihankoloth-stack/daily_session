import 'package:flutter/material.dart';

/// Design tokens, breakpoints, and animation timings for Auth screens.
class AuthConstants {
  AuthConstants._();

  // Brand & surface palette
  static const Color pageBackground = Color(0xFFF3F7FF);
  static const Color brandNavy = Color(0xFF1B2559);
  static const Color primaryBlue = Color(0xFF1D4ED8);
  static const Color darkLoadingNavy = Color(0xFF0B1440);
  static const Color successGreen = Color(0xFF12B886);
  static const Color errorRed = Color(0xFFFF5D73);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color cardBorder = Color(0xFFE3E9F8);
  static const Color fieldBorder = Color(0xFFD5DFEE);
  static const Color fieldFill = Color(0xFFFAFCFF);
  static const Color darkText = Color(0xFF111C44);
  static const Color mutedText = Color(0xFF5A6987);

  // Responsive layout breakpoints
  static const double desktopBreakpoint = 900;
  static const double tabletBreakpoint = 600;
  static const double cardMaxWidth = 460;
  static const double desktopSnackBarWidth = 420;
  static const double minTouchTarget = 48;

  // Shared hero & timing configuration
  static const String logoAsset = 'assets/images/logo.png';
  static const String logoHeroTag = 'auth-brand-logo';

  static const Duration pageTransitionDuration = Duration(milliseconds: 400);
  static const Duration staggerDelay = Duration(milliseconds: 80);
  static const Duration interactionDuration = Duration(milliseconds: 240);
  static const Duration buttonMorphDuration = Duration(milliseconds: 450);
  static const Duration buttonSuccessDuration = Duration(milliseconds: 900);
  static const Duration buttonErrorDuration = Duration(milliseconds: 1800);
}
