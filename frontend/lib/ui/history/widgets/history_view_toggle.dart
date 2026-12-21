import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_palette.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';

/// Kontrol dua keadaan untuk beralih antara tampilan foto dan tampilan daftar.
class HistoryViewToggle extends StatelessWidget {
  final HistoryViewMode mode;
  final ValueChanged<HistoryViewMode> onChanged;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;

  const HistoryViewToggle({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    final foreground = palette.foreground;
    final borderColor = palette.toggleBorder;

    return Container(
      decoration: BoxDecoration(
        color: palette.toggleBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: isHighContrast ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildButton(
            context,
            modeValue: HistoryViewMode.photo,
            icon: Icons.grid_view_rounded,
            label: strings.viewPhotoMode,
            foreground: foreground,
          ),
          _buildButton(
            context,
            modeValue: HistoryViewMode.list,
            icon: Icons.view_list_rounded,
            label: strings.viewListMode,
            foreground: foreground,
          ),
        ],
      ),
    );
  }

  Widget _buildButton(
    BuildContext context, {
    required HistoryViewMode modeValue,
    required IconData icon,
    required String label,
    required Color foreground,
  }) {
    final palette = HistoryPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    final selected = mode == modeValue;
    final selectedBackground = palette.foreground;
    final selectedForeground = palette.background;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: selected ? null : () => onChanged(modeValue),
            borderRadius: BorderRadius.circular(11),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? selectedBackground : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                icon,
                size: 22,
                color: selected ? selectedForeground : foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
