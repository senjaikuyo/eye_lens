import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_segmented_control.dart';

class ThemeSelectorTile extends StatelessWidget {
  final bool isDark;
  final bool isHighContrast;
  final AppStrings strings;
  final ThemeMode selectedThemeMode;
  final ValueChanged<ThemeMode> onThemeSelected;

  const ThemeSelectorTile({
    super.key,
    required this.isDark,
    required this.isHighContrast,
    required this.strings,
    required this.selectedThemeMode,
    required this.onThemeSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ControlPalette(isDark: isDark, isHighContrast: isHighContrast);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.theme,
            style: TextStyle(
              color: palette.onSurface,
              fontSize: 19,
              fontWeight: isHighContrast ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          AppSegmentedControl<ThemeMode>(
            palette: palette,
            values: const [ThemeMode.light, ThemeMode.dark, ThemeMode.system],
            labels: [strings.themeLight, strings.themeDark, strings.themeSystem],
            selected: selectedThemeMode,
            onSelected: onThemeSelected,
          ),
        ],
      ),
    );
  }
}
