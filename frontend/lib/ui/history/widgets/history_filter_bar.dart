import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_filter.dart';

/// Bar filter dan ringkasan jumlah hasil pada layar riwayat.
class HistoryFilterBar extends StatelessWidget {
  final HistoryFilter filter;
  final int filteredCount;
  final int totalCount;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onOpenFilter;
  final VoidCallback onReset;

  const HistoryFilterBar({
    super.key,
    required this.filter,
    required this.filteredCount,
    required this.totalCount,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onOpenFilter,
    required this.onReset,
  });

  Color get _foreground => isDark ? Colors.white : AppColors.black;
  Color get _muted => isHighContrast
      ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
      : (isDark ? const Color(0xFF999999) : const Color(0xFF718096));
  Color get _border => isHighContrast
      ? _foreground
      : (isDark ? const Color(0xFF555555) : const Color(0xFFCBD5E0));

  @override
  Widget build(BuildContext context) {
    final countText = filter.isActive
        ? strings.filterResults(filteredCount, totalCount)
        : strings.historyCount(totalCount);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onOpenFilter,
                  icon: const Icon(Icons.tune_rounded, size: 20),
                  label: Text(
                    filter.isActive
                        ? strings.filterWithCount(filter.activeCount)
                        : strings.filter,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _foreground,
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    side: BorderSide(color: _border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (filter.isActive) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: strings.filterResetTooltip,
                    onPressed: onReset,
                    icon: Icon(
                      Icons.filter_alt_off_rounded,
                      color: _foreground,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (filter.isActive) ...[
            Text(
              _activeSummary(),
              style: TextStyle(
                color: _foreground,
                fontSize: 14,
                fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w600,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 2),
          ],
          Semantics(
            liveRegion: true,
            child: Text(
              countText,
              style: TextStyle(
                color: _muted,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _activeSummary() {
    final parts = <String>[];
    switch (filter.source) {
      case HistorySourceFilter.all:
        break;
      case HistorySourceFilter.camera:
        parts.add(strings.filterSourceCamera);
      case HistorySourceFilter.gallery:
        parts.add(strings.filterSourceGallery);
    }
    switch (filter.date) {
      case HistoryDateFilter.all:
        break;
      case HistoryDateFilter.today:
        parts.add(strings.filterToday);
      case HistoryDateFilter.last7Days:
        parts.add(strings.filterLast7Days);
      case HistoryDateFilter.last30Days:
        parts.add(strings.filterLast30Days);
    }
    switch (filter.sync) {
      case HistorySyncFilter.all:
        break;
      case HistorySyncFilter.synced:
        parts.add(strings.synced);
      case HistorySyncFilter.notSynced:
        parts.add(strings.notSynced);
    }
    return parts.join(' • ');
  }
}
