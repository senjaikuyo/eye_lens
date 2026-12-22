import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_segmented_control.dart';

class LanguageSelectorTile extends StatelessWidget {
  final bool isDark;
  final bool isHighContrast;
  final AppStrings strings;
  final String selectedLanguage;
  final ValueChanged<String> onLanguageSelected;

  const LanguageSelectorTile({
    super.key,
    required this.isDark,
    required this.isHighContrast,
    required this.strings,
    required this.selectedLanguage,
    required this.onLanguageSelected,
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
            strings.languageApp,
            style: TextStyle(
              color: palette.onSurface,
              fontSize: 19,
              fontWeight: isHighContrast ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          AppSegmentedControl<String>(
            palette: palette,
            values: const ['Indonesian', 'English'],
            labels: [strings.indonesian, strings.english],
            selected: selectedLanguage,
            onSelected: onLanguageSelected,
          ),
        ],
      ),
    );
  }
}
