import 'package:flutter/material.dart';

/// Shared spacing, shape, and touch-target values for the app UI.
class AppSpacing {
  AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  static const double touchTarget = 44;
  static const double radiusControl = 12;
  static const double radiusCard = 16;
  static const double radiusSheet = 20;
}

/// Shared typography for page-level headings; color remains theme-aware.
class AppTypography {
  AppTypography._();

  static TextStyle pageTitle(Color color) => TextStyle(
    color: color,
    fontSize: 29,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
  );
}
