import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_back_button.dart';
import 'package:eye_lens/ui/shared/ocr_engine_badge.dart';

class SpeechTopActionBar extends StatelessWidget {
  final bool isDark;
  final AppStrings strings;
  final VoidCallback onBackPressed;
  final VoidCallback onAppearancePressed;
  final VoidCallback onSettingsTap;
  final VoidCallback onFeedbackTap;
  final VoidCallback onFaqTap;
  final bool showAppearanceButton;
  final bool? usedOnlineOcr;
  final GlobalKey? appearanceButtonKey;

  const SpeechTopActionBar({
    super.key,
    required this.isDark,
    required this.strings,
    required this.onBackPressed,
    required this.onAppearancePressed,
    required this.onSettingsTap,
    required this.onFeedbackTap,
    required this.onFaqTap,
    this.showAppearanceButton = true,
    this.usedOnlineOcr,
    this.appearanceButtonKey,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        // Back Button
        AppBackButton(
          onPressed: onBackPressed,
          color: showAppearanceButton && !isDark
              ? AppColors.black
              : Colors.white,
          tooltip: strings.back,
        ),

        Expanded(
          child: Center(
            child: usedOnlineOcr == null
                ? const SizedBox.shrink()
                : OcrEngineBadge(isOnline: usedOnlineOcr!, isDark: isDark),
          ),
        ),

        // "Aa" Appearance Button (hanya tampil di mode teks)
        if (showAppearanceButton) ...[
          KeyedSubtree(
            key: appearanceButtonKey,
            child: _buildCircleButton(
              onTap: onAppearancePressed,
              child: Text(
                'Aa',
                style: textTheme.labelLarge?.copyWith(
                  color: _circleFg,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],

        // Three Dots Overflow Menu
        _buildCircleButton(
          child: Theme(
            data: Theme.of(context).copyWith(
              popupMenuTheme: PopupMenuThemeData(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            child: PopupMenuButton<String>(
              icon: Icon(AppIcons.moreOptions, color: _circleFg, size: 26),
              padding: EdgeInsets.zero,
              onSelected: (value) {
                if (value == 'settings') {
                  onSettingsTap();
                } else if (value == 'feedback') {
                  onFeedbackTap();
                } else if (value == 'faq') {
                  onFaqTap();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'settings',
                  height: 52,
                  child: Text(
                    strings.settings,
                    style: textTheme.bodyLarge?.copyWith(
                      color: isDark ? Colors.white : AppColors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'feedback',
                  height: 52,
                  child: Text(
                    strings.feedback,
                    style: textTheme.bodyLarge?.copyWith(
                      color: isDark ? Colors.white : AppColors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'faq',
                  height: 52,
                  child: Text(
                    strings.faq,
                    style: textTheme.bodyLarge?.copyWith(
                      color: isDark ? Colors.white : AppColors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Lingkaran selalu putih dengan ikon hitam; di mode teks terang
  // garis tepi dibuat lebih tegas agar tidak menyatu dengan latar putih.
  bool get _onLightText => showAppearanceButton && !isDark;
  Color get _circleFg => Colors.black;

  Widget _buildCircleButton({VoidCallback? onTap, required Widget child}) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: _onLightText
              ? AppColors.greyDarkBorder
              : AppColors.lightBorderStrong,
          width: _onLightText ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Center(child: child),
        ),
      ),
    );
  }
}
