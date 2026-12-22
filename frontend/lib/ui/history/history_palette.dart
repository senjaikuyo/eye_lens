import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_design_tokens.dart';

/// Palet warna terpusat untuk seluruh komponen UI riwayat agar mendukung
/// mode gelap dan kontras tinggi secara konsisten tanpa warna hex berulang.
class HistoryPalette {
  final bool isDark;
  final bool isHighContrast;

  const HistoryPalette({required this.isDark, this.isHighContrast = false});

  Color get background => isDark ? AppColors.black : AppColors.white;

  Color get foreground => isDark ? AppColors.white : AppColors.black;

  Color get sheetBackground =>
      isDark ? AppColors.darkSurfaceSubtle : AppColors.white;

  Color get surface => isDark ? AppColors.darkSurface : AppColors.white;

  Color get muted => isHighContrast
      ? (isDark
            ? AppColors.darkTextHighContrastMuted
            : AppColors.lightTextHighContrastMuted)
      : (isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted);

  Color get mutedDefault =>
      isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted;

  Color get emptySubtitle =>
      isDark ? AppColors.darkIconHint : AppColors.lightTextMuted;

  Color get iconOnMuted => isHighContrast ? foreground : muted;

  // Ikut token divider bersama: 12% tanpa kontras tinggi, 55% dan
  // 1,5dp saat kontras tinggi (bukan foreground penuh yang silau).
  Color get divider =>
      ControlPalette(isDark: isDark, isHighContrast: isHighContrast).divider;

  double get dividerThickness => ControlPalette(
    isDark: isDark,
    isHighContrast: isHighContrast,
  ).dividerThickness;

  Color get cardBorder => isHighContrast
      ? foreground
      : (isDark ? AppColors.darkDivider : AppColors.lightCardBorder);

  Color get controlBorder => isHighContrast
      ? foreground
      : (isDark ? AppColors.darkControlBorder : AppColors.lightControlBorder);

  Color get controlBorderDefault =>
      isDark ? AppColors.darkControlBorder : AppColors.lightControlBorder;

  Color get toggleBorder => isHighContrast
      ? foreground
      : (isDark ? AppColors.darkBorderStrong : AppColors.lightBorderStrong);

  Color get chipBackground => isHighContrast
      ? background
      : (isDark ? AppColors.darkSurface : AppColors.lightSurfaceSubtle);

  Color get chipSelectedBackground =>
      isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceSubtle;

  Color get toggleBackground =>
      isDark ? AppColors.darkSurface : AppColors.lightSurfaceSubtle;

  Color get emptyCircleBackground =>
      isDark ? AppColors.darkSurface : AppColors.lightSurfaceMuted;

  Color get emptyIcon =>
      isDark ? AppColors.darkIconEmpty : AppColors.lightIconMuted;

  Color get filterEmptyIcon =>
      isDark ? AppColors.darkIconEmptyMuted : AppColors.lightIconMuted;

  Color get photoPlaceholderBackground =>
      isDark ? AppColors.darkSurfaceSubtle : AppColors.greyLight;

  Color get photoPlaceholderActiveBackground =>
      isDark ? AppColors.darkSurfaceSubtle : AppColors.lightSurfaceMuted;

  Color get photoFallbackIcon => isHighContrast
      ? foreground
      : (isDark
            ? AppColors.darkPhotoFallbackIcon
            : AppColors.lightPhotoFallbackIcon);

  Color get dialogMessage =>
      isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

  Color get dialogNote =>
      isDark ? AppColors.darkTextSubtle : AppColors.lightTextSubtle;

  Color statusColor({required bool isSynced}) => isSynced
      ? (isDark ? AppColors.statusSyncedDark : AppColors.statusSyncedLight)
      : (isDark ? AppColors.statusPendingDark : AppColors.statusPendingLight);
}
