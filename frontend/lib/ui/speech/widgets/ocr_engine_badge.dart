import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';

/// Indikator mesin OCR yang benar-benar membaca gambar ini:
/// Online (Gemini) atau Offline (PaddleOCR lokal, termasuk fallback).
class OcrEngineBadge extends StatelessWidget {
  final bool usedOnlineOcr;
  final bool isDark;
  final AppStrings strings;

  const OcrEngineBadge({
    super.key,
    required this.usedOnlineOcr,
    required this.isDark,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final label = usedOnlineOcr
        ? strings.ocrEngineOnline
        : strings.ocrEngineOffline;
    final foreground = isDark ? AppColors.white : AppColors.black;
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isDark
                ? AppColors.darkControlBorder
                : AppColors.lightControlBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              usedOnlineOcr
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              size: 18,
              color: foreground,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
