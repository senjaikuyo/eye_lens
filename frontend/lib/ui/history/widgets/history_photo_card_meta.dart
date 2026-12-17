import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';

/// Bagian judul, tanggal, jumlah kata, dan status sinkronisasi pada kartu riwayat.
class HistoryPhotoCardMeta extends StatelessWidget {
  final HistoryModel item;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;

  const HistoryPhotoCardMeta({
    super.key,
    required this.item,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
  });

  bool get _isSynced => item.statusSinkron == 1;

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? Colors.white : AppColors.black;
    final mutedColor = isHighContrast
        ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
        : (isDark ? const Color(0xFF999999) : const Color(0xFF718096));
    final statusColor = _isSynced
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final metaStyle = TextStyle(
      color: mutedColor,
      fontSize: 14,
      fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w500,
      height: 1.4,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.judul,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: titleColor,
              fontSize: 17,
              fontWeight: isHighContrast ? FontWeight.w800 : FontWeight.w600,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.formattedDate,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: metaStyle,
          ),
          const SizedBox(height: 2),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 2,
            children: [
              Text(
                strings.wordCount(item.jumlahKata),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: metaStyle,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isSynced
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_upload_rounded,
                    size: 16,
                    color: statusColor,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _isSynced ? strings.synced : strings.notSynced,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: metaStyle.copyWith(color: statusColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
