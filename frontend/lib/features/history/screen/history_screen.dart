import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/models/history_model.dart';
import 'package:eye_lens/core/services/display_preferences_provider.dart';
import 'package:eye_lens/core/services/riwayat_photo_store.dart';
import 'package:eye_lens/features/history/logic/history_provider.dart';
import 'package:eye_lens/features/history/screen/widgets/history_delete_dialog.dart';
import 'package:eye_lens/features/history/screen/widgets/history_empty_state.dart';
import 'package:eye_lens/features/history/screen/widgets/history_error_state.dart';
import 'package:eye_lens/features/history/screen/widgets/history_filter_bar.dart';
import 'package:eye_lens/features/history/screen/widgets/history_filter_empty_state.dart';
import 'package:eye_lens/features/history/screen/widgets/history_filter_sheet.dart';
import 'package:eye_lens/features/history/screen/widgets/history_header.dart';
import 'package:eye_lens/features/history/screen/widgets/history_photo_card.dart';
import 'package:eye_lens/features/speech/screen/speech_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final historyProvider = context.read<HistoryProvider>();
        historyProvider.loadRiwayat();
        _triggerSync();
      }
    });
  }

  Future<bool> _triggerSync({bool showFailure = false}) async {
    if (!mounted) return false;
    final historyProvider = context.read<HistoryProvider>();
    final success = await historyProvider.syncToServer();

    if (!success && showFailure && mounted) {
      _showError(AppStrings.of(context, listen: false).syncFailed);
    }
    return success;
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final historyProvider = context.read<HistoryProvider>();
    await historyProvider.loadRiwayat();
    if (!mounted) return;
    await historyProvider.syncToServer();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<bool> _handleDeleteSingle(
    HistoryModel item,
    AppStrings strings,
    bool isDark,
  ) async {
    final confirmed = await HistoryDeleteDialog.showDeleteSingle(
      context,
      strings: strings,
      isDark: isDark,
    );
    if (confirmed != true || !mounted) return false;

    final idRiwayat = item.idRiwayat;
    if (idRiwayat == null) {
      _showError(strings.historyDeleteFailed);
      return false;
    }

    final deleted = await context.read<HistoryProvider>().deleteRiwayat(
      idRiwayat,
    );
    if (!deleted && mounted) {
      _showError(strings.historyDeleteFailed);
    }
    return deleted;
  }

  Future<void> _handleClearAll(AppStrings strings, bool isDark) async {
    final confirmed = await HistoryDeleteDialog.showClearAll(
      context,
      strings: strings,
      isDark: isDark,
    );
    if (confirmed != true || !mounted) return;

    final cleared = await context.read<HistoryProvider>().clearAll();
    if (!cleared && mounted) {
      _showError(strings.historyClearFailed);
    }
  }

  Future<void> _seedDummyHistory(AppStrings strings) async {
    final inserted = await context.read<HistoryProvider>().seedDummyRiwayat();
    if (!mounted || inserted == 0) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(strings.seedDummySuccess(inserted)),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openRiwayatItem(HistoryModel item) async {
    final bytes = await RiwayatPhotoStore.instance.readBytes(item.fotoPath);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => SpeechScreen(
          text: item.isiTeks,
          hasImage: bytes != null,
          imageBytes: bytes,
        ),
      ),
    );
  }

  Future<void> _openFilterSheet(
    AppStrings strings,
    bool isDark,
    bool isHighContrast,
  ) async {
    final historyProvider = context.read<HistoryProvider>();
    final applied = await HistoryFilterSheet.show(
      context,
      initialFilter: historyProvider.filter,
      strings: strings,
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    if (!mounted || applied == null) return;
    historyProvider.applyFilter(applied);
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<DisplayPreferencesProvider>();
    final historyProvider = context.watch<HistoryProvider>();
    final isDark = themeProvider.isDark(context);
    final isHighContrast = themeProvider.isHighContrast;
    final strings = AppStrings.of(context);
    final historyList = historyProvider.items;

    final dividerColor = isHighContrast
        ? (isDark ? Colors.white : Colors.black)
        : (isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEDEDED));
    final dividerThickness = isHighContrast ? 1.5 : 0.8;

    return Scaffold(
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HistoryHeader(
              strings: strings,
              isDark: isDark,
              isHighContrast: isHighContrast,
              isSyncing: historyProvider.isSyncing,
              hasItems: historyProvider.hasItems,
              onBack: () => Navigator.of(context).pop(),
              onSync: () => _triggerSync(showFailure: true),
              onClearAll: () => _handleClearAll(strings, isDark),
              onSeedDummy: kDebugMode ? () => _seedDummyHistory(strings) : null,
            ),
            Divider(
              color: dividerColor,
              thickness: dividerThickness,
              height: 1,
            ),
            if (historyProvider.hasItems) ...[
              HistoryFilterBar(
                filter: historyProvider.filter,
                filteredCount: historyProvider.filteredCount,
                totalCount: historyProvider.totalCount,
                strings: strings,
                isDark: isDark,
                isHighContrast: isHighContrast,
                onOpenFilter: () =>
                    _openFilterSheet(strings, isDark, isHighContrast),
                onReset: historyProvider.resetFilters,
              ),
              Divider(
                color: dividerColor,
                thickness: dividerThickness,
                height: 1,
              ),
            ],
            Expanded(
              child: _buildBody(
                strings: strings,
                isDark: isDark,
                isHighContrast: isHighContrast,
                historyProvider: historyProvider,
                historyList: historyList,
                dividerColor: dividerColor,
                dividerThickness: dividerThickness,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required AppStrings strings,
    required bool isDark,
    required bool isHighContrast,
    required HistoryProvider historyProvider,
    required List<HistoryModel> historyList,
    required Color dividerColor,
    required double dividerThickness,
  }) {
    if (historyProvider.isLoading && !historyProvider.hasItems) {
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

    if (!historyProvider.hasItems) {
      return RefreshIndicator(
        onRefresh: _refresh,
        color: isDark ? Colors.white : Colors.black,
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        child: historyProvider.errorMessage != null
            ? HistoryErrorState(
                strings: strings,
                isDark: isDark,
                onRetry: _refresh,
              )
            : HistoryEmptyState(strings: strings, isDark: isDark),
      );
    }

    if (historyList.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        color: isDark ? Colors.white : Colors.black,
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        child: HistoryFilterEmptyState(
          strings: strings,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onReset: historyProvider.resetFilters,
        ),
      );
    }

    final textScaler = MediaQuery.textScalerOf(context);

    return RefreshIndicator(
      onRefresh: _refresh,
      color: isDark ? Colors.white : Colors.black,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const horizontalPadding = 16.0;
          const crossAxisSpacing = 12.0;
          const mainAxisSpacing = 14.0;
          final availableWidth = constraints.maxWidth - (horizontalPadding * 2);
          final scale = textScaler.scale(1);
          // Pada layar sempit atau teks sistem besar, satu kolom menjaga teks
          // tetap terbaca tanpa overflow.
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
                onTap: () => _openRiwayatItem(item),
                onDelete: () => _handleDeleteSingle(item, strings, isDark),
              );
            },
          );
        },
      ),
    );
  }
}
