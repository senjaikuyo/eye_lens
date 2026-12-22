import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/config/app_strings.dart';

/// Banner non-intrusif di bagian atas layar baca ketika paket suara offline
/// untuk bahasa terdeteksi belum terpasang di HP.
class MissingVoicePackBanner extends StatelessWidget {
  final bool isVisible;
  final bool isDark;
  final bool isHighContrast;
  final double topOffset;
  final AppStrings strings;
  final String missingLanguageCode;
  final String fallbackLanguageCode;
  final VoidCallback onDownloadTap;
  final VoidCallback onDismiss;

  const MissingVoicePackBanner({
    super.key,
    required this.isVisible,
    required this.isDark,
    required this.isHighContrast,
    required this.topOffset,
    required this.strings,
    required this.missingLanguageCode,
    required this.fallbackLanguageCode,
    required this.onDownloadTap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    if (!isVisible) return const SizedBox.shrink();

    final backgroundColor = isHighContrast
        ? (isDark ? Colors.black : Colors.white)
        : (isDark ? const Color(0xFF1F2937) : const Color(0xFFFFFBEB));
    final borderColor = isHighContrast
        ? (isDark ? Colors.yellowAccent : AppColors.black)
        : (isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706));
    final titleColor = isDark ? Colors.white : AppColors.black;
    final bodyColor = isDark
        ? const Color(0xFFE5E7EB)
        : const Color(0xFF374151);

    return Positioned(
      top: topOffset,
      left: 16,
      right: 16,
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: isHighContrast ? 2.2 : 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.record_voice_over_outlined,
                      color: borderColor,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.missingVoicePackTitle(missingLanguageCode),
                            style: TextStyle(
                              color: titleColor,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            strings.missingVoicePackMessage(
                              missingLanguageCode,
                              fallbackLanguageCode,
                            ),
                            style: TextStyle(
                              color: bodyColor,
                              fontSize: 13.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      TextButton(
                        onPressed: onDismiss,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          foregroundColor: bodyColor,
                        ),
                        child: Text(
                          strings.closeLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: onDownloadTap,
                        icon: const Icon(AppIcons.download, size: 18),
                        label: Text(
                          strings.downloadVoicePack,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          backgroundColor: isHighContrast
                              ? (isDark ? Colors.yellowAccent : AppColors.black)
                              : const Color(0xFFD97706),
                          foregroundColor: isHighContrast && isDark
                              ? AppColors.black
                              : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
