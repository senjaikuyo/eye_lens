import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';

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
    final titleColor = isDark ? Colors.white : AppColors.black;
    final contentColor = isDark
        ? const Color(0xFFCCCCCC)
        : const Color(0xFF555555);
    final cancelColor = isDark
        ? const Color(0xFFAAAAAA)
        : const Color(0xFF777777);

    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.alertErrorBg.withValues(
              alpha: isDark ? 0.18 : 0.1,
            ),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.delete_outline_rounded,
            color: AppColors.alertErrorBg,
            size: 26,
          ),
        ),
        iconPadding: const EdgeInsets.only(top: 24, bottom: 8),
        titlePadding: const EdgeInsets.symmetric(horizontal: 24),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: titleColor,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: contentColor, fontSize: 15, height: 1.45),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(
              foregroundColor: cancelColor,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.alertErrorBg,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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
