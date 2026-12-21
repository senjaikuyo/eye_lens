import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_filter.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_choice_chip.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Lembar pilihan filter waktu riwayat.
///
/// Mengembalikan filter yang dipilih pengguna, atau `null` bila lembar ditutup
/// tanpa memilih. Pilihan langsung diterapkan tanpa tombol konfirmasi.
Future<HistoryTimeFilter?> showHistoryTimeFilterSheet(
  BuildContext context, {
  required HistoryTimeFilter initialFilter,
  required AppStrings strings,
  required bool isDark,
  required bool isHighContrast,
}) {
  final palette = HistoryPalette(
    isDark: isDark,
    isHighContrast: isHighContrast,
  );
  final titleColor = palette.foreground;
  final sheetBg = palette.sheetBackground;
  final borderColor = palette.controlBorder;
  final handleColor = palette.controlBorderDefault;

  return showModalBottomSheet<HistoryTimeFilter>(
    context: context,
    backgroundColor: sheetBg,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: handleColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                strings.filterTitle,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 18,
                  fontWeight: isHighContrast
                      ? FontWeight.w800
                      : FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              for (final option in HistoryTimeFilter.values) ...[
                HistoryFilterChoiceChip(
                  label: _labelFor(option, strings),
                  selected: option == initialFilter,
                  isDark: isDark,
                  isHighContrast: isHighContrast,
                  borderColor: borderColor,
                  onTap: () => sheetContext.navigator.pop(option),
                ),
                if (option != HistoryTimeFilter.values.last)
                  const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      );
    },
  );
}

String _labelFor(HistoryTimeFilter filter, AppStrings strings) {
  return switch (filter) {
    HistoryTimeFilter.all => strings.filterAll,
    HistoryTimeFilter.today => strings.filterToday,
    HistoryTimeFilter.thisWeek => strings.filterThisWeek,
    HistoryTimeFilter.thisMonth => strings.filterThisMonth,
  };
}
