import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/widgets/history_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_error_state.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_list_view.dart';
import 'package:eye_lens/ui/history/widgets/history_photo_grid_view.dart';

/// Konten utama layar riwayat: status memuat, kosong, galat, tampilan daftar,
/// atau grid foto per bulan.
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

  HistoryPalette get _palette =>
      HistoryPalette(isDark: isDark, isHighContrast: isHighContrast);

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
        : HistoryPhotoGridView(
            items: historyList,
            strings: strings,
            isDark: isDark,
            isHighContrast: isHighContrast,
            onOpenItem: onOpenItem,
            onDeleteItem: onDeleteItem,
            now: now,
          );
    return _wrapRefresh(content);
  }

  Widget _wrapRefresh(Widget child) {
    final palette = _palette;
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: palette.foreground,
      backgroundColor: palette.surface,
      child: child,
    );
  }

  Widget _buildLoadingState() {
    final palette = _palette;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: palette.foreground,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            strings.loadingHistory,
            style: TextStyle(
              color: palette.mutedDefault,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
