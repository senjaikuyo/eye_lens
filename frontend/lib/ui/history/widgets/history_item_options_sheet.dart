import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';

/// Lembar opsi bersama untuk item riwayat pada tampilan foto maupun daftar.
Future<void> showHistoryItemOptionsSheet(
  BuildContext context, {
  required HistoryModel item,
  required AppStrings strings,
  required bool isDark,
  required bool isHighContrast,
  required VoidCallback onOpen,
  required Future<bool> Function() onDelete,
  bool showSource = true,
  bool showSyncStatus = true,
}) {
  final isSynced = item.statusSinkron == 1;
  final titleColor = isDark ? AppColors.white : AppColors.black;
  final sheetBg = isDark ? const Color(0xFF141414) : AppColors.white;
  final mutedColor = isHighContrast
      ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
      : (isDark ? const Color(0xFF999999) : const Color(0xFF718096));
  final statusColor = isSynced
      ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
      : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
  final dividerColor = isHighContrast
      ? titleColor
      : (isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE5E7EB));

  final sourceLabel = _sourceLabel(item.sumber, strings);
  final metaParts = <String>[
    if (showSource) sourceLabel,
    item.formattedDate,
    strings.wordCount(item.jumlahKata),
  ];

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: sheetBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.judul,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    metaParts.join(' • '),
                    style: TextStyle(color: mutedColor, fontSize: 14),
                  ),
                  if (showSyncStatus)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isSynced
                              ? Icons.cloud_done_rounded
                              : Icons.cloud_upload_rounded,
                          size: 16,
                          color: statusColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isSynced ? strings.synced : strings.notSynced,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(color: dividerColor, height: 1),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.play_circle_outline, color: titleColor),
                title: Text(
                  strings.openAndRead,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onOpen();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.alertErrorBg,
                ),
                title: Text(
                  strings.delete,
                  style: const TextStyle(
                    color: AppColors.alertErrorBg,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onDelete();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _sourceLabel(String sumber, AppStrings strings) {
  final source = sumber.toLowerCase();
  if (source.contains('galeri') || source.contains('gallery')) {
    return strings.filterSourceGallery;
  }
  if (source.contains('kamera') || source.contains('camera')) {
    return strings.filterSourceCamera;
  }
  return sumber;
}
