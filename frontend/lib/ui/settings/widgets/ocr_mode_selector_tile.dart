import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/app_segmented_control.dart';

/// Pilihan mode OCR (Otomatis/Offline) dengan segmented control bersama,
/// sama seperti pilihan bahasa aplikasi dan tema.
class OcrModeSelectorTile extends StatelessWidget {
  final bool isDark;
  final bool isHighContrast;
  final AppStrings strings;
  final String selectedMode;
  final ValueChanged<String> onModeSelected;

  const OcrModeSelectorTile({
    super.key,
    required this.isDark,
    required this.isHighContrast,
    required this.strings,
    required this.selectedMode,
    required this.onModeSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ControlPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    final selected = selectedMode == 'offline' ? 'offline' : 'otomatis';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.ocrMode,
            style: TextStyle(
              color: palette.onSurface,
              fontSize: 19,
              fontWeight: isHighContrast ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            selected == 'offline'
                ? strings.ocrModeOfflineSubtitle
                : strings.ocrModeAutomaticSubtitle,
            style: TextStyle(
              color: palette.muted,
              fontSize: 14,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 10),
          AppSegmentedControl<String>(
            palette: palette,
            values: const ['otomatis', 'offline'],
            labels: [strings.ocrModeAutomatic, strings.ocrModeOffline],
            selected: selected,
            onSelected: onModeSelected,
          ),
        ],
      ),
    );
  }
}
