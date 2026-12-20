import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_screen_actions.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_bar.dart';
import 'package:eye_lens/ui/history/widgets/history_header.dart';
import 'package:eye_lens/ui/history/widgets/history_screen_body.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/utils/context_extensions.dart';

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
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    final dividerColor = palette.divider;
    final dividerThickness = palette.dividerThickness;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HistoryHeader(
              strings: strings,
              isDark: isDark,
              isHighContrast: isHighContrast,
              hasItems: history.hasItems,
              onBack: () => context.navigator.pop(),
              onClearAll: () =>
                  HistoryScreenActions.clearAll(context, strings, isDark),
            ),
            Divider(
              color: dividerColor,
              thickness: dividerThickness,
              height: 1,
            ),
            if (history.hasItems) ...[
              HistoryFilterBar(
                timeFilter: history.timeFilter,
                filteredCount: history.filteredCount,
                totalCount: history.totalCount,
                viewMode: history.viewMode,
                strings: strings,
                isDark: isDark,
                isHighContrast: isHighContrast,
                onTimeFilterChanged: history.applyTimeFilter,
                onViewModeChanged: history.setViewMode,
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
