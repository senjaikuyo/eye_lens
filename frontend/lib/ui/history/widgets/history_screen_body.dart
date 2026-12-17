import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/widgets/history_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_error_state.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_photo_card.dart';

/// Konten utama layar riwayat: status memuat, kosong, galat, atau grid kartu foto.
class HistoryScreenBody extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final HistoryProvider historyProvider;
  final Future<void> Function() onRefresh;
  final ValueChanged<HistoryModel> onOpenItem;
  final Future<bool> Function(HistoryModel) onDeleteItem;

  const HistoryScreenBody({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.historyProvider,
    required this.onRefresh,
    required this.onOpenItem,
    required this.onDeleteItem,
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

    return _wrapRefresh(_buildGrid(context, historyList));
  }

  Widget _wrapRefresh(Widget child) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: isDark ? Colors.white : Colors.black,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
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
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            strings.loadingHistory,
            style: TextStyle(
              color: isDark
                  ? const Color(0xFF999999)
                  : const Color(0xFF718096),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context, List<HistoryModel> historyList) {
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const horizontalPadding = 16.0;
        const crossAxisSpacing = 12.0;
        const mainAxisSpacing = 14.0;
        final availableWidth = constraints.maxWidth - (horizontalPadding * 2);
        final scale = textScaler.scale(1);
        final crossAxisCount = (availableWidth < 336 || scale > 1.15) ? 1 : 2;
        final cellWidth =
            (availableWidth - crossAxisSpacing * (crossAxisCount - 1)) /
            crossAxisCount;
        final mainAxisExtent = HistoryPhotoCard.gridExtent(
          cellWidth: cellWidth,
          textScaler: textScaler,
        );

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            24,
          ),
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: historyList.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: crossAxisSpacing,
            mainAxisSpacing: mainAxisSpacing,
            mainAxisExtent: mainAxisExtent,
          ),
          itemBuilder: (context, index) {
            final item = historyList[index];
            return HistoryPhotoCard(
              item: item,
              strings: strings,
              isDark: isDark,
              isHighContrast: isHighContrast,
              onTap: () => onOpenItem(item),
              onDelete: () => onDeleteItem(item),
            );
          },
        );
      },
    );
  }
}
