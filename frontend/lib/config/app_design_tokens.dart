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

/// Satu sumber warna kontrol di seluruh aplikasi.
///
/// Bahasa EyeLens adalah inversi hitam-putih: yang terpilih/aktif selalu
/// warna berlawanan dari latar, jadi tidak pernah menyatu. Kontras tinggi
/// bukan warna baru: abu dibuang, border memakai foreground 1,5px, dan
/// teks muted diperkuat. Bentuk kontrol tidak berubah.
class ControlPalette {
  final bool isDark;
  final bool isHighContrast;

  const ControlPalette({required this.isDark, this.isHighContrast = false});

  Color get surface => isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  Color get surfaceCard => isHighContrast
      ? surface
      : (isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF4F6F9));
  Color get onSurface => isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  Color get muted => isHighContrast
      ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
      : (isDark ? const Color(0xFFCCCCCC) : const Color(0xFF555555));

  /// Garis pembagi antarbaris: tipis 12% tanpa kontras tinggi; saat
  /// kontras tinggi 55% dan 1,5dp — jelas terlihat tapi tidak putih
  /// penuh yang silau.
  Color get divider =>
      onSurface.withValues(alpha: isHighContrast ? 0.55 : 0.12);
  double get dividerThickness => isHighContrast ? 1.5 : 1;

  Color get controlBorder => isHighContrast
      ? onSurface
      : (isDark ? const Color(0xFF999999) : const Color(0xFF757575));
  double get controlBorderWidth => isHighContrast ? 1.5 : 1;
  Color get selectedBg => onSurface;
  Color get selectedFg => surface;
  Color get danger =>
      isDark ? const Color(0xFFFF5C73) : const Color(0xFFC81E3A);
  Color get onDanger =>
      isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  Color get link =>
      isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
  Color get trackOff =>
      isDark ? const Color(0xFF3A3A3A) : const Color(0xFFD9D9D9);
  Color get sliderInactive =>
      isDark ? const Color(0xFF666666) : const Color(0xFFBDBDBD);
}
