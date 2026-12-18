import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_back_button.dart';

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
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
      child: Row(
        children: [
          AppBackButton(
            onPressed: onBack,
            color: foreground,
            tooltip: strings.back,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              strings.history,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 29,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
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
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 24,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
