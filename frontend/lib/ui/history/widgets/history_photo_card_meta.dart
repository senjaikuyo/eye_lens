import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_month_grouper.dart';
import 'package:eye_lens/ui/history/widgets/history_item_options_sheet.dart';

/// Baris bawah ringkas pada kartu foto riwayat: timestamp di kiri dan tombol
/// menu titik tiga di kanan (ala Google Lens), menggunakan palet warna EyeLens.
class HistoryPhotoCardMeta extends StatelessWidget {
  final HistoryModel item;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onOpen;
  final Future<bool> Function() onDelete;
  final DateTime? now;

  const HistoryPhotoCardMeta({
    super.key,
    required this.item,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onOpen,
    required this.onDelete,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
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

    return Row(
      children: [
        Expanded(
          child: Text(
            timestamp,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: mutedColor,
              fontSize: 13.5,
              fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w500,
              height: 1.3,
            ),
          ),
        ),
        SizedBox(
          width: 36,
          height: 36,
          child: IconButton(
            padding: EdgeInsets.zero,
            tooltip: strings.moreOptions,
            onPressed: () => showHistoryItemOptionsSheet(
              context,
              item: item,
              strings: strings,
              isDark: isDark,
              isHighContrast: isHighContrast,
              onOpen: onOpen,
              onDelete: onDelete,
            ),
            icon: Icon(Icons.more_vert_rounded, size: 20, color: iconColor),
          ),
        ),
      ],
    );
  }
}
