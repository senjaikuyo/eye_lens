import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_month_grouper.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/widgets/history_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_error_state.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_list_view.dart';
import 'package:eye_lens/ui/history/widgets/history_photo_card.dart';

/// Konten utama layar riwayat: status memuat, kosong, galat, atau grid foto
/// yang dikelompokkan per bulan ala Google Lens.
class HistoryScreenBody extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final HistoryProvider historyProvider;
  final Future<void> Function() onRefresh;
  final ValueChanged<HistoryModel> onOpenItem;
  final Future<bool> Function(HistoryModel) onDeleteItem;
  final DateTime? now;

  const HistoryScreenBody({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.historyProvider,
    required this.onRefresh,
    required this.onOpenItem,
    required this.onDeleteItem,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final historyList = historyProvider.items;

    if (historyProvider.isLoading && !historyProvider.hasItems) {
      return _buildLoadingState();
    }

    if (!historyProvider.hasItems) {
      return _wrapRefresh(
        historyProvider.errorMessage != null
            ? HistoryErrorState(
                strings: strings,
                isDark: isDark,
                onRetry: onRefresh,
              )
            : HistoryEmptyState(strings: strings, isDark: isDark),
      );
    }

    if (historyList.isEmpty) {
      return _wrapRefresh(
        HistoryFilterEmptyState(
          strings: strings,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onReset: historyProvider.resetFilters,
        ),
      );
    }

    final content = historyProvider.viewMode == HistoryViewMode.list
        ? HistoryListView(
            items: historyList,
            strings: strings,
            isDark: isDark,
            isHighContrast: isHighContrast,
            onOpenItem: onOpenItem,
            onDeleteItem: onDeleteItem,
            now: now,
          )
        : _buildGroupedGrid(context, historyList);
    return _wrapRefresh(content);
  }

  Widget _wrapRefresh(Widget child) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: isDark ? AppColors.white : AppColors.black,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : AppColors.white,
      child: child,
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: isDark ? AppColors.white : AppColors.black,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            strings.loadingHistory,
            style: TextStyle(
              color: isDark ? const Color(0xFF999999) : const Color(0xFF718096),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedGrid(
    BuildContext context,
    List<HistoryModel> historyList,
  ) {
    final textScaler = MediaQuery.textScalerOf(context);
    final sections = groupHistoryByMonth(
      historyList,
      strings: strings,
      now: now,
    );
    final sectionTitleColor = isDark ? AppColors.white : AppColors.black;

    return LayoutBuilder(
      builder: (context, constraints) {
        const horizontalPadding = 16.0;
        const crossAxisSpacing = 12.0;
        const mainAxisSpacing = 14.0;
        final availableWidth = constraints.maxWidth - (horizontalPadding * 2);
        final scale = textScaler.scale(1);
        final crossAxisCount = (availableWidth < 260 || scale > 1.75) ? 1 : 2;
        final cellWidth =
            (availableWidth - crossAxisSpacing * (crossAxisCount - 1)) /
            crossAxisCount;
        final mainAxisExtent = HistoryPhotoCard.gridExtent(
          cellWidth: cellWidth,
          textScaler: textScaler,
        );

        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            for (var sIdx = 0; sIdx < sections.length; sIdx++) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  sIdx == 0 ? 12 : 20,
                  horizontalPadding,
                  10,
                ),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    sections[sIdx].title,
                    style: TextStyle(
                      color: sectionTitleColor,
                      fontSize: 18,
                      fontWeight: isHighContrast
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  0,
                  horizontalPadding,
                  sIdx == sections.length - 1 ? 24 : 0,
                ),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: crossAxisSpacing,
                    mainAxisSpacing: mainAxisSpacing,
                    mainAxisExtent: mainAxisExtent,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final item = sections[sIdx].items[index];
                    return HistoryPhotoCard(
                      item: item,
                      strings: strings,
                      isDark: isDark,
                      isHighContrast: isHighContrast,
                      onTap: () => onOpenItem(item),
                      onDelete: () => onDeleteItem(item),
                      now: now,
                    );
                  }, childCount: sections[sIdx].items.length),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
