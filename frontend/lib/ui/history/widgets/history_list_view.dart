import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/widgets/history_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_tile.dart';

/// Header layar riwayat (tombol kembali, judul, tombol sync, dan hapus semua).
/// Dipakai oleh: [HistoryScreen].
class HistoryHeader extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isSyncing;
  final bool hasItems;
  final VoidCallback onBack;
  final VoidCallback onSync;
  final VoidCallback onClearAll;

  const HistoryHeader({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isSyncing,
    required this.hasItems,
    required this.onBack,
    required this.onSync,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFD9D9D9),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              onPressed: onBack,
              icon: Icon(
                Icons.arrow_back_rounded,
                color: isDark ? Colors.white : Colors.black,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              strings.history,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.black,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
          if (isSyncing)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
            )
          else
            IconButton(
              icon: Icon(
                Icons.sync_rounded,
                color: isDark ? Colors.white : Colors.black,
              ),
              onPressed: onSync,
            ),
          if (hasItems)
            TextButton(
              onPressed: onClearAll,
              child: Text(
                strings.clearAll,
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Daftar riwayat dengan pull-to-refresh, indikator loading, dan state kosong.
/// Dipakai oleh: [HistoryScreen].
class HistoryListView extends StatelessWidget {
  final List<HistoryModel> items;
  final bool isLoading;
  final bool isDark;
  final bool isHighContrast;
  final Color dividerColor;
  final double dividerThickness;
  final AppStrings strings;
  final Future<void> Function() onRefresh;
  final ValueChanged<HistoryModel> onTapItem;
  final ValueChanged<HistoryModel> onDeleteItem;

  const HistoryListView({
    super.key,
    required this.items,
    required this.isLoading,
    required this.isDark,
    required this.isHighContrast,
    required this.dividerColor,
    required this.dividerThickness,
    required this.strings,
    required this.onRefresh,
    required this.onTapItem,
    required this.onDeleteItem,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading && items.isEmpty) {
      return Center(
        child: CircularProgressIndicator(
          color: isDark ? Colors.white : Colors.black,
        ),
      );
    }
    if (items.isEmpty) {
      return HistoryEmptyState(strings: strings, isDark: isDark);
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: isDark ? Colors.black : Colors.white,
      backgroundColor: isDark ? Colors.white : Colors.black,
      child: ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: items.length,
        separatorBuilder: (_, _) => Divider(
          color: dividerColor,
          thickness: dividerThickness,
          height: 1,
        ),
        itemBuilder: (_, index) {
          final item = items[index];
          return HistoryTile(
            item: item,
            isDark: isDark,
            isHighContrast: isHighContrast,
            onTap: () => onTapItem(item),
            onDelete: () => onDeleteItem(item),
          );
        },
      ),
    );
  }
}
