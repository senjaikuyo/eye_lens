import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';

/// Header layar riwayat berisi tombol kembali, judul, hapus semua, dan sinkronisasi.
class HistoryHeader extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final bool isSyncing;
  final bool hasItems;
  final VoidCallback onBack;
  final VoidCallback onSync;
  final VoidCallback onClearAll;
  final VoidCallback? onSeedDummy;

  const HistoryHeader({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.isSyncing,
    required this.hasItems,
    required this.onBack,
    required this.onSync,
    required this.onClearAll,
    this.onSeedDummy,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = isDark ? Colors.white : AppColors.black;
    final backBackground = isDark
        ? const Color(0xFF2A2A2A)
        : const Color(0xFFD9D9D9);
    final backBorder = isHighContrast
        ? Border.all(color: foreground, width: 1.5)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: backBackground,
              shape: BoxShape.circle,
              border: backBorder,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: strings.back,
              onPressed: onBack,
              icon: Icon(Icons.arrow_back_rounded, color: foreground, size: 22),
            ),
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
          if (onSeedDummy != null)
            SizedBox(
              width: 40,
              height: 40,
              child: IconButton(
                padding: EdgeInsets.zero,
                tooltip: strings.seedDummyTitle,
                onPressed: onSeedDummy,
                icon: Icon(Icons.science_rounded, color: foreground, size: 22),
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
                  Icons.delete_rounded,
                  color: AppColors.alertErrorBg,
                  size: 24,
                ),
              ),
            ),
          SizedBox(
            width: 40,
            height: 40,
            child: isSyncing
                ? Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: foreground,
                      ),
                    ),
                  )
                : IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: strings.syncNow,
                    onPressed: onSync,
                    icon: Icon(Icons.sync_rounded, color: foreground, size: 24),
                  ),
          ),
        ],
      ),
    );
  }
}
