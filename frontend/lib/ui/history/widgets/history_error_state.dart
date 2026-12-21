import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/ui/history/history_palette.dart';

/// Tampilan galat saat daftar riwayat gagal dimuat dari penyimpanan lokal.
class HistoryErrorState extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onRetry;

  const HistoryErrorState({
    super.key,
    required this.strings,
    required this.isDark,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HistoryPalette(isDark: isDark);
    final titleColor = palette.foreground;
    final mutedColor = palette.mutedDefault;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: AppColors.alertErrorBg.withValues(
                        alpha: isDark ? 0.18 : 0.1,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.cloud_off_rounded,
                      color: AppColors.alertErrorBg,
                      size: 42,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    strings.historyLoadFailed,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.historyLoadFailedSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: mutedColor,
                      fontSize: 15,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(AppIcons.refresh, size: 20),
                    label: Text(strings.retry),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: titleColor,
                      side: BorderSide(color: palette.controlBorderDefault),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
