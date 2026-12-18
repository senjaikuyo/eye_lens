import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_month_grouper.dart';
import 'package:eye_lens/ui/history/widgets/history_item_options_sheet.dart';

/// Baris daftar riwayat: judul hasil OCR sebagai info utama dan waktu
/// pemindaian sebagai info tambahan, tanpa foto/sumber/status sinkron.
class HistoryListItem extends StatelessWidget {
  final HistoryModel item;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onTap;
  final Future<bool> Function() onDelete;
  final DateTime? now;

  const HistoryListItem({
    super.key,
    required this.item,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onTap,
    required this.onDelete,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? Colors.white : AppColors.black;
    final mutedColor = isHighContrast
        ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
        : (isDark ? const Color(0xFF999999) : const Color(0xFF718096));
    final iconColor = isHighContrast
        ? (isDark ? AppColors.white : AppColors.black)
        : mutedColor;
    final timestamp = formatHistoryCardTime(
      item.waktuDateTime,
      strings: strings,
      now: now,
    );

    return Semantics(
      button: true,
      label: '${item.judul}, $timestamp',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.judul,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: titleColor,
                          fontSize: 16,
                          fontWeight: isHighContrast
                              ? FontWeight.w800
                              : FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        timestamp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: mutedColor,
                          fontSize: 13.5,
                          fontWeight: isHighContrast
                              ? FontWeight.w700
                              : FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 44,
                  height: 44,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: strings.moreOptions,
                    onPressed: () => showHistoryItemOptionsSheet(
                      context,
                      item: item,
                      strings: strings,
                      isDark: isDark,
                      isHighContrast: isHighContrast,
                      onOpen: onTap,
                      onDelete: onDelete,
                      showSource: false,
                      showSyncStatus: false,
                    ),
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: iconColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
