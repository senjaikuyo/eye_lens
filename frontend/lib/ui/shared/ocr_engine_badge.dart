import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';

/// Badge status mesin OCR: chip lembut tint 12% warna status,
/// titik + teks persis "Online" / "Offline".
/// Latar tint dibuat solid agar terbaca di atas foto kamera maupun
/// latar layar hasil baca, terang dan gelap.
class OcrEngineBadge extends StatelessWidget {
  final bool isOnline;
  final bool isDark;

  const OcrEngineBadge({
    super.key,
    required this.isOnline,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = isOnline
        ? (isDark ? AppColors.statusSyncedDark : AppColors.statusSyncedLight)
        : (isDark ? AppColors.statusPendingDark : AppColors.statusPendingLight);
    final background = Color.alphaBlend(
      statusColor.withValues(alpha: 0.12),
      isDark ? AppColors.darkSurface : Colors.white,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            isOnline ? 'Online' : 'Offline',
            style: TextStyle(
              color: statusColor,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
