import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_screen_actions.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_bar.dart';
import 'package:eye_lens/ui/history/widgets/history_header.dart';
import 'package:eye_lens/ui/history/widgets/history_screen_body.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';

/// Layar daftar riwayat hasil pindaian pengguna dengan filter dan kartu foto.
/// Terhubung ke: [HistoryProvider], [HistoryScreenBody], [HistoryScreenActions].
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
      if (!mounted) return;
      context.read<HistoryProvider>().loadRiwayat();
      HistoryScreenActions.triggerSync(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final display = context.watch<DisplayPreferencesProvider>();
    final history = context.watch<HistoryProvider>();
    final isDark = display.isDark(context);
    final isHighContrast = display.isHighContrast;
    final strings = AppStrings.of(context);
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
              isSyncing: history.isSyncing,
              hasItems: history.hasItems,
              onBack: () => Navigator.of(context).pop(),
              onSync: () =>
                  HistoryScreenActions.triggerSync(context, showFailure: true),
              onClearAll: () =>
                  HistoryScreenActions.clearAll(context, strings, isDark),
              onSeedDummy: kDebugMode
                  ? () => HistoryScreenActions.seedDummy(context, strings)
                  : null,
            ),
            Divider(color: dividerColor, thickness: dividerThickness, height: 1),
            if (history.hasItems) ...[
              HistoryFilterBar(
                filter: history.filter,
                filteredCount: history.filteredCount,
                totalCount: history.totalCount,
                strings: strings,
                isDark: isDark,
                isHighContrast: isHighContrast,
                onOpenFilter: () => HistoryScreenActions.openFilterSheet(
                  context,
                  strings: strings,
                  isDark: isDark,
                  isHighContrast: isHighContrast,
                ),
                onReset: history.resetFilters,
              ),
              Divider(
                color: dividerColor,
                thickness: dividerThickness,
                height: 1,
              ),
            ],
            Expanded(
              child: HistoryScreenBody(
                strings: strings,
                isDark: isDark,
                isHighContrast: isHighContrast,
                historyProvider: history,
                onRefresh: () => HistoryScreenActions.refresh(context),
                onOpenItem: (item) =>
                    HistoryScreenActions.openItem(context, item),
                onDeleteItem: (item) => HistoryScreenActions.deleteSingle(
                  context,
                  item,
                  strings,
                  isDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
