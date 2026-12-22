import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/utils/context_extensions.dart';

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
}) {
  final palette = HistoryPalette(
    isDark: isDark,
    isHighContrast: isHighContrast,
  );
  final titleColor = palette.foreground;
  final sheetBg = palette.sheetBackground;
  final mutedColor = palette.muted;
  final dividerColor = palette.cardBorder;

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
                  sheetContext.navigator.pop();
                  onOpen();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  AppIcons.clear,
                  color: AppColors.clearActionRed,
                ),
                title: Text(
                  strings.delete,
                  style: const TextStyle(
                    color: AppColors.clearActionRed,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  sheetContext.navigator.pop();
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
