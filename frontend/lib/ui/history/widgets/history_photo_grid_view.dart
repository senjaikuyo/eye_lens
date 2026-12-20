import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_month_grouper.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/history/widgets/history_photo_card.dart';

/// Grid foto riwayat yang dikelompokkan per bulan ala Google Lens.
class HistoryPhotoGridView extends StatelessWidget {
  final List<HistoryModel> items;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final ValueChanged<HistoryModel> onOpenItem;
  final Future<bool> Function(HistoryModel) onDeleteItem;
  final DateTime? now;

  const HistoryPhotoGridView({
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
    final textScaler = MediaQuery.textScalerOf(context);
    final sections = groupHistoryByMonth(items, strings: strings, now: now);
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );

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
                      color: palette.foreground,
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
