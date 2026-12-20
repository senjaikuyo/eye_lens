import 'package:flutter/material.dart';

import 'package:eye_lens/ui/history/history_palette.dart';

/// Tombol pilihan filter ramah aksesibilitas pada lembar filter riwayat.
class HistoryFilterChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final bool isHighContrast;
  final Color borderColor;
  final VoidCallback onTap;

  const HistoryFilterChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.isHighContrast,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    final selectedBackground = palette.foreground;
    final selectedForeground = palette.background;
    final unselectedBackground = palette.chipSelectedBackground;
    final unselectedForeground = palette.foreground;
    final optionBorder = Border.all(
      color: selected ? selectedBackground : borderColor,
      width: isHighContrast ? 1.5 : 1,
    );

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? selectedBackground : unselectedBackground,
              borderRadius: BorderRadius.circular(12),
              border: optionBorder,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 20,
                  color: selected ? selectedForeground : unselectedForeground,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? selectedForeground
                          : unselectedForeground,
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
