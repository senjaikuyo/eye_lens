import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/ui/shared/app_switch.dart';
import 'package:eye_lens/ui/settings/widgets/appearance/appearance_box_container.dart';

/// Blok pengaturan kontras tinggi.
///
/// Seluruh blok dapat ditekan, bukan hanya sakelar di kanan, sehingga
/// pengguna low vision bisa mengetuk area mana pun (ikon, label, atau padding)
/// untuk mengubah nilai. Hanya ada satu handler â€” pada [AppearanceBoxContainer]
/// â€” agar satu ketukan tidak pernah memicu dua perubahan (On -> Off -> On).
class HighContrastTile extends StatelessWidget {
  final bool isDark;
  final bool isHighContrast;
  final String label;
  final VoidCallback onToggle;

  const HighContrastTile({
    super.key,
    required this.isDark,
    required this.isHighContrast,
    required this.label,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: isHighContrast,
      label: label,
      hint: isHighContrast ? 'Nonaktifkan' : 'Aktifkan',
      child: ExcludeSemantics(
        child: AppearanceBoxContainer(
          isDark: isDark,
          isHighContrast: isHighContrast,
          onTap: onToggle,
          child: Row(
            children: [
              Icon(
                Icons.contrast_rounded,
                color: isDark ? Colors.white : Colors.black,
                size: 26,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: ControlPalette(isDark: isDark).onSurface,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // Indikator visual saja; ketukan sudah ditangani blok di atas.
              ExcludeSemantics(
                child: IgnorePointer(
                  child: AppSwitch(
                    palette: ControlPalette(
                      isDark: isDark,
                      isHighContrast: isHighContrast,
                    ),
                    value: isHighContrast,
                    onChanged: (_) {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
