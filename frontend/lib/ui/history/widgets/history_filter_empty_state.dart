import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_palette.dart';

/// Tampilan saat tidak ada item riwayat yang cocok dengan filter aktif.
class HistoryFilterEmptyState extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onReset;

  const HistoryFilterEmptyState({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    final titleColor = palette.foreground;
    final mutedColor = palette.muted;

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
                      color: palette.emptyCircleBackground,
                      shape: BoxShape.circle,
                      border: isHighContrast
                          ? Border.all(color: titleColor, width: 1.5)
                          : null,
                    ),
                    child: Icon(
                      Icons.filter_alt_off_rounded,
                      color: palette.filterEmptyIcon,
                      size: 44,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    strings.filterNoResultsTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.filterNoResultsSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: mutedColor,
                      fontSize: 15,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onReset,
                      icon: const Icon(Icons.filter_alt_off_rounded, size: 20),
                      label: Text(strings.filterShowAll),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.foreground,
                        foregroundColor: palette.background,
                        minimumSize: const Size.fromHeight(48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        side: isHighContrast
                            ? BorderSide(color: titleColor, width: 1.5)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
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
