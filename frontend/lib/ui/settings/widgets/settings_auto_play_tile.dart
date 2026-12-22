import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/ui/shared/app_switch.dart';
import 'package:eye_lens/ui/settings/widgets/settings_list_tile.dart';

class SettingsAutoPlayTile extends StatelessWidget {
  final bool value;
  final bool isDark;
  final bool isHighContrast;
  final String title;
  final String subtitle;
  final String semanticsLabel;
  final ValueChanged<bool> onChanged;

  const SettingsAutoPlayTile({
    super.key,
    required this.value,
    required this.isDark,
    required this.isHighContrast,
    required this.title,
    required this.subtitle,
    required this.semanticsLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: semanticsLabel,
      child: SettingsListTile(
        icon: Icon(
          Icons.graphic_eq_rounded,
          color: isDark ? Colors.white : Colors.black,
          size: 24,
        ),
        trailing: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AppSwitch(
              palette: ControlPalette(
                isDark: isDark,
                isHighContrast: isHighContrast,
              ),
              value: value,
              onChanged: onChanged,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                color: ControlPalette(isDark: isDark).onSurface,
                fontSize: 19,
                fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                color: ControlPalette(
                  isDark: isDark,
                  isHighContrast: isHighContrast,
                ).muted,
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
