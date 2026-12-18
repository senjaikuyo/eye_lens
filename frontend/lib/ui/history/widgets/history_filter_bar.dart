import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_filter.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/widgets/history_time_filter_sheet.dart';
import 'package:eye_lens/ui/history/widgets/history_view_toggle.dart';

/// Bar ringkas pada layar riwayat: jumlah hasil, satu ikon filter waktu, dan
/// pengalih tampilan foto/daftar.
class HistoryFilterBar extends StatelessWidget {
  final HistoryTimeFilter timeFilter;
  final int filteredCount;
  final int totalCount;
  final HistoryViewMode viewMode;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final ValueChanged<HistoryTimeFilter> onTimeFilterChanged;
  final ValueChanged<HistoryViewMode> onViewModeChanged;

  const HistoryFilterBar({
    super.key,
    required this.timeFilter,
    required this.filteredCount,
    required this.totalCount,
    required this.viewMode,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onTimeFilterChanged,
    required this.onViewModeChanged,
  });

  Color get _foreground => isDark ? Colors.white : AppColors.black;
  Color get _muted => isHighContrast
      ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
      : (isDark ? const Color(0xFF999999) : const Color(0xFF718096));
  Color get _border => isHighContrast
      ? _foreground
      : (isDark ? const Color(0xFF555555) : const Color(0xFFCBD5E0));

  Future<void> _openFilterSheet(BuildContext context) async {
    final selected = await showHistoryTimeFilterSheet(
      context,
      initialFilter: timeFilter,
      strings: strings,
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    if (!context.mounted || selected == null) return;
    onTimeFilterChanged(selected);
  }

  Widget _buildFilterButton(BuildContext context, bool isActive) {
    final background = isActive
        ? (isDark ? Colors.white : AppColors.black)
        : (isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF4F6F9));
    final foreground = isActive
        ? (isDark ? Colors.black : Colors.white)
        : _foreground;
    final borderColor = isActive ? background : _border;

    return Semantics(
      button: true,
      selected: isActive,
      label: strings.filter,
      child: Tooltip(
        message: strings.filter,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openFilterSheet(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: borderColor,
                  width: isHighContrast ? 1.5 : 1,
                ),
              ),
              child: Icon(Icons.tune_rounded, size: 22, color: foreground),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final countText = timeFilter == HistoryTimeFilter.all
        ? strings.historyCount(totalCount)
        : strings.filterResults(filteredCount, totalCount);
    final isFilterActive = timeFilter != HistoryTimeFilter.all;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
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
          ),
          const SizedBox(width: 10),
          _buildFilterButton(context, isFilterActive),
          const SizedBox(width: 8),
          HistoryViewToggle(
            mode: viewMode,
            onChanged: onViewModeChanged,
            strings: strings,
            isDark: isDark,
            isHighContrast: isHighContrast,
          ),
        ],
      ),
    );
  }
}
