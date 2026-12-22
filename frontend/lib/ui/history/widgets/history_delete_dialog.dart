import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Dialog konfirmasi penghapusan satu item atau seluruh riwayat.
class HistoryDeleteDialog {
  static Future<bool?> showDeleteSingle(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
  }) {
    return _show(
      context,
      isDark: isDark,
      title: strings.deleteConfirmTitle,
      message: strings.deleteConfirmMessage,
      confirmLabel: strings.delete,
      cancelLabel: strings.cancel,
    );
  }

  static Future<bool?> showClearAll(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
  }) {
    return _show(
      context,
      isDark: isDark,
      title: strings.clearAll,
      message: strings.clearAllConfirmMessage,
      confirmLabel: strings.clearAll,
      cancelLabel: strings.cancel,
    );
  }

  static Future<bool?> _show(
    BuildContext context, {
    required bool isDark,
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
  }) {
    final palette = HistoryPalette(isDark: isDark);

    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFFFF5C73)
                : const Color(0xFFC81E3A),
            shape: BoxShape.circle,
          ),
          child: Icon(
            AppIcons.clear,
            color: isDark ? Colors.black : Colors.white,
            size: 26,
          ),
        ),
        iconPadding: const EdgeInsets.only(top: 24, bottom: 8),
        titlePadding: const EdgeInsets.symmetric(horizontal: 24),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.foreground,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.dialogMessage,
            fontSize: 15,
            height: 1.45,
          ),
        ),
        actionsAlignment: MainAxisAlignment.end,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          TextButton(
            onPressed: () => context.navigator.pop(false),
            style: TextButton.styleFrom(
              foregroundColor: palette.dialogNote,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => context.navigator.pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: palette.isDark ? const Color(0xFFFF5C73) : const Color(0xFFC81E3A),
              foregroundColor: palette.isDark ? Colors.black : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }
}
