import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/ui/settings/widgets/settings_list_tile.dart';
import 'package:eye_lens/ui/shared/app_switch.dart';

/// Baris pengaturan kontras tinggi, bersih tanpa box/kartu seperti baris
/// Putar otomatis suara: ikon, label, dan sakelar langsung di latar.
///
/// Seluruh baris dapat ditekan, bukan hanya sakelar di kanan, sehingga
/// pengguna low vision bisa mengetuk area mana pun (ikon, label, atau padding)
/// untuk mengubah nilai. Hanya ada satu handler — pada [SettingsListTile] —
/// agar satu ketukan tidak pernah memicu dua perubahan (On -> Off -> On).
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
        child: SettingsListTile(
          onTap: onToggle,
          icon: Icon(
            Icons.contrast_rounded,
            color: isDark ? Colors.white : Colors.black,
            size: 24,
          ),
          trailing: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              // Indikator visual saja; ketukan sudah ditangani baris di atas.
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
          ),
          child: Text(
            label,
            style: TextStyle(
              color: ControlPalette(isDark: isDark).onSurface,
              fontSize: 19,
              fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
