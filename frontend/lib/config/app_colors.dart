import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Core Monochrome
  static const Color black = Color(0xFF000000);
  static const Color white = Color(0xFFFFFFFF);

  // Greys & Surfaces
  static const Color greyLight = Color(0xFFF2F2F2);
  static const Color greyDarkBorder = Color(0xFF757575);
  static const Color buttonGrey = Color(0xFFD9D9D9);
  static const Color darkSurfaceSubtle = Color(0xFF141414);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkSurfaceElevated = Color(0xFF252525);
  static const Color lightSurfaceSubtle = Color(0xFFF4F6F9);
  static const Color lightSurfaceMuted = Color(0xFFF2F4F7);

  // Dividers & Borders
  static const Color darkDivider = Color(0xFF2A2A2A);
  static const Color lightDivider = Color(0xFFEDEDED);
  static const Color lightCardBorder = Color(0xFFE5E7EB);
  static const Color darkBorderStrong = Color(0xFF3A3A3A);
  static const Color lightBorderStrong = Color(0xFFD0D7DE);
  static const Color darkControlBorder = Color(0xFF555555);
  static const Color lightControlBorder = Color(0xFFCBD5E0);

  // Accent & Links
  static const Color linkBlue = Color(0xFF3B82F6);
  static const Color accentGreen = Color(0xFF22C55E);
  static const Color accentYellow = Color(0xFFFACC15);

  // Status
  static const Color statusSyncedDark = Color(0xFF34D399);
  static const Color statusSyncedLight = Color(0xFF047857);
  static const Color statusPendingDark = Color(0xFFFBBF24);
  static const Color statusPendingLight = Color(0xFFB45309);

  // Text & Icons
  static const Color textPrimary = Color(0xFF000000);
  static const Color textOnDark = Color(0xFFFFFFFF);
  static const Color darkTextHighContrastMuted = Color(0xFFE0E0E0);
  static const Color lightTextHighContrastMuted = Color(0xFF333333);
  static const Color darkTextMuted = Color(0xFF999999);
  static const Color lightTextMuted = Color(0xFF718096);
  static const Color darkTextSecondary = Color(0xFFCCCCCC);
  static const Color lightTextSecondary = Color(0xFF555555);
  static const Color darkTextSubtle = Color(0xFFAAAAAA);
  static const Color lightTextSubtle = Color(0xFF777777);
  static const Color darkIconEmpty = Color(0xFF666666);
  static const Color darkIconEmptyMuted = Color(0xFF777777);
  static const Color darkIconHint = Color(0xFF888888);
  static const Color lightIconMuted = Color(0xFFA0AEC0);
  static const Color darkPhotoFallbackIcon = Color(0xFFB0B0C3);
  static const Color lightPhotoFallbackIcon = Color(0xFF4A5568);

  // Error & Alerts
  // Merah cerah terkalibrasi (#D8224E) dengan rasio kontras 4.9:1 terhadap teks putih (lulus WCAG AA)
  static const Color alertErrorBg = Color(0xFFD8224E);
  static const Color clearActionRed = Color(0xFFFF0006);
  static const Color alertErrorBorder = Color(0xFFB71C40);
}
