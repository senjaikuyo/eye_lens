import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/config/app_strings.dart';

class LanguageBottomSheet {
  static void show(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
    required String selectedLanguage,
    required ValueChanged<String> onLanguageSelected,
    bool indonesianVoiceAvailable = true,
    bool englishVoiceAvailable = true,
    VoidCallback? onDownloadVoiceTap,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bottomSheetContext) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title & Close Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          strings.speechLanguage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark ? Colors.white : AppColors.black,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () => Navigator.of(bottomSheetContext).pop(),
                        icon: Icon(
                          AppIcons.close,
                          color: isDark ? Colors.white : AppColors.black,
                          size: 26,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Option 1: Auto (ID / EN)
                  _buildLanguageOption(
                    title: strings.speechLanguageAuto,
                    subtitle: strings.speechLanguageAutoSubtitle,
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? AppColors.linkBlue.withValues(alpha: 0.22)
                            : const Color(0xFFDBEAFE),
                      ),
                      child: Icon(
                        Icons.translate_rounded,
                        size: 20,
                        color: isDark
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFF1D4ED8),
                      ),
                    ),
                    isSelected: selectedLanguage == 'Auto',
                    isDark: isDark,
                    onTap: () {
                      onLanguageSelected('Auto');
                      Navigator.of(bottomSheetContext).pop();
                    },
                  ),
                  const SizedBox(height: 14),

                  // Option 2: Indonesia
                  _buildLanguageOption(
                    title: 'Indonesia',
                    subtitle: indonesianVoiceAvailable
                        ? null
                        : strings.voicePackMissingBadge,
                    subtitleIsWarning: !indonesianVoiceAvailable,
                    leading: _buildFlagIcon('assets/images/flag_indonesia.png'),
                    isSelected: selectedLanguage == 'Indonesia',
                    isDark: isDark,
                    onTap: () {
                      onLanguageSelected('Indonesia');
                      Navigator.of(bottomSheetContext).pop();
                    },
                  ),
                  const SizedBox(height: 14),

                  // Option 3: English
                  _buildLanguageOption(
                    title: 'English',
                    subtitle: englishVoiceAvailable
                        ? null
                        : strings.voicePackMissingBadge,
                    subtitleIsWarning: !englishVoiceAvailable,
                    leading: _buildFlagIcon('assets/images/flag_usa.png'),
                    isSelected: selectedLanguage == 'English',
                    isDark: isDark,
                    onTap: () {
                      onLanguageSelected('English');
                      Navigator.of(bottomSheetContext).pop();
                    },
                  ),

                  if ((!indonesianVoiceAvailable || !englishVoiceAvailable) &&
                      onDownloadVoiceTap != null) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(bottomSheetContext).pop();
                        onDownloadVoiceTap();
                      },
                      icon: const Icon(AppIcons.download),
                      label: Text(
                        strings.downloadVoicePack,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: isDark
                            ? Colors.white
                            : AppColors.black,
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF60A5FA)
                              : AppColors.black,
                          width: 1.4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildFlagIcon(String flagAsset) {
    return Container(
      width: 36,
      height: 36,
      decoration: const BoxDecoration(shape: BoxShape.circle),
      child: ClipOval(
        child: Image.asset(flagAsset, width: 36, height: 36, fit: BoxFit.cover),
      ),
    );
  }

  static Widget _buildLanguageOption({
    required String title,
    String? subtitle,
    bool subtitleIsWarning = false,
    required Widget leading,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final subtitleColor = subtitleIsWarning
        ? (isDark ? AppColors.statusPendingDark : AppColors.statusPendingLight)
        : (isDark ? const Color(0xFFB0B8C4) : const Color(0xFF4B5563));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF2A3444) : const Color(0xFFEDF4FC))
                : (isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceSubtle),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? (isDark ? AppColors.linkBlue : AppColors.black)
                  : (isDark
                        ? AppColors.darkBorderStrong
                        : AppColors.lightBorderStrong),
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: isDark ? Colors.white : AppColors.black,
                        fontSize: 19,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: subtitleColor,
                          fontSize: 13,
                          fontWeight: subtitleIsWarning
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? (isDark ? AppColors.linkBlue : AppColors.black)
                        : (isDark
                              ? const Color(0xFF666666)
                              : AppColors.darkTextMuted),
                    width: 2.0,
                  ),
                ),
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? AppColors.linkBlue
                                : AppColors.black,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
