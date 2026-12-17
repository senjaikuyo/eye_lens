import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';

/// Bagian opsi filter dengan judul aksesibel dan tata letak Wrap.
class HistoryFilterSection extends StatelessWidget {
  final String title;
  final Color foreground;
  final List<Widget> options;

  const HistoryFilterSection({
    super.key,
    required this.title,
    required this.foreground,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              color: foreground,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: options),
      ],
    );
  }
}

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
    final selectedBackground = isDark ? Colors.white : AppColors.black;
    final selectedForeground = isDark ? Colors.black : Colors.white;
    final unselectedBackground = isDark
        ? const Color(0xFF252525)
        : const Color(0xFFF4F6F9);
    final unselectedForeground = isDark ? Colors.white : AppColors.black;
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
