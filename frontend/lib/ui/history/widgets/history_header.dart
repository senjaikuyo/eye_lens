import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_back_button.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';

/// Header layar riwayat berisi tombol kembali, judul, dan hapus semua.
class HistoryHeader extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final bool hasItems;
  final VoidCallback onBack;
  final VoidCallback onClearAll;

  const HistoryHeader({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.hasItems,
    required this.onBack,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = isDark ? Colors.white : AppColors.black;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          AppBackButton(
            onPressed: onBack,
            color: foreground,
            tooltip: strings.back,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              strings.history,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.pageTitle(foreground),
            ),
          ),
          if (hasItems)
            SizedBox(
              width: 40,
              height: 40,
              child: IconButton(
                padding: EdgeInsets.zero,
                tooltip: strings.clearAll,
                onPressed: onClearAll,
                icon: Icon(
                  AppIcons.clear,
                  size: 28,
                  color: isDark
                      ? const Color(0xFFFF6B6B)
                      : AppColors.clearActionRed,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
