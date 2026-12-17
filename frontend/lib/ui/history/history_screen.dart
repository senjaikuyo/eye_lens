import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/widgets/history_delete_dialog.dart';
import 'package:eye_lens/ui/history/widgets/history_list_view.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/speech/speech_screen.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar daftar riwayat hasil pindaian pengguna.
/// Terhubung ke: [HistoryProvider], [SpeechScreen].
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
      _triggerSync();
    });
  }

  Future<void> _triggerSync() async {
    if (mounted) await context.read<HistoryProvider>().syncToServer();
  }

  Future<void> _deleteSingle(HistoryModel item, AppStrings s, bool isDark) async {
    final ok = await HistoryDeleteDialog.showDeleteSingle(
      context,
      strings: s,
      isDark: isDark,
    );
    if (ok == true && mounted && item.idRiwayat != null) {
      await context.read<HistoryProvider>().deleteRiwayat(item.idRiwayat!);
    }
  }

  Future<void> _clearAll(AppStrings s, bool isDark) async {
    final ok = await HistoryDeleteDialog.showClearAll(
      context,
      strings: s,
      isDark: isDark,
    );
    if (ok == true && mounted) await context.read<HistoryProvider>().clearAll();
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
            const SizedBox(height: 12),
            HistoryHeader(
              strings: strings,
              isDark: isDark,
              isSyncing: history.isSyncing,
              hasItems: history.items.isNotEmpty,
              onBack: () => context.navigator.pop(),
              onSync: _triggerSync,
              onClearAll: () => _clearAll(strings, isDark),
            ),
            const SizedBox(height: 20),
            Divider(color: dividerColor, thickness: dividerThickness, height: 1),
            Expanded(
              child: HistoryListView(
                items: history.items,
                isLoading: history.isLoading,
                isDark: isDark,
                isHighContrast: isHighContrast,
                dividerColor: dividerColor,
                dividerThickness: dividerThickness,
                strings: strings,
                onRefresh: _triggerSync,
                onTapItem: (item) => context.navigator.push(
                  MaterialPageRoute(
                    builder: (_) => SpeechScreen(text: item.isiTeks, hasImage: false),
                  ),
                ),
                onDeleteItem: (item) => _deleteSingle(item, strings, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
