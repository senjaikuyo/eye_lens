import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/history/widgets/history_list_item.dart';

/// Daftar datar riwayat untuk mode tampilan daftar.
///
/// Urutan item mengikuti urutan dari provider (terbaru lebih dulu) agar
/// identik dengan tampilan foto.
class HistoryListView extends StatelessWidget {
  final List<HistoryModel> items;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final ValueChanged<HistoryModel> onOpenItem;
  final Future<bool> Function(HistoryModel) onDeleteItem;
  final DateTime? now;

  const HistoryListView({
    super.key,
    required this.items,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onOpenItem,
    required this.onDeleteItem,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: items.length,
      separatorBuilder: (context, index) => Divider(
        color: palette.divider,
        thickness: palette.dividerThickness,
        height: 1,
        indent: 20,
        endIndent: 20,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        return HistoryListItem(
          item: item,
          strings: strings,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onTap: () => onOpenItem(item),
          onDelete: () => onDeleteItem(item),
          now: now,
        );
      },
    );
  }
}
