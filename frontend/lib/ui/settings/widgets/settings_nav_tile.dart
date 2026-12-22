import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/ui/settings/widgets/settings_list_tile.dart';

class SettingsNavTile extends StatelessWidget {
  final IconData iconData;
  final String label;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onTap;

  const SettingsNavTile({
    super.key,
    required this.iconData,
    required this.label,
    required this.isDark,
    required this.isHighContrast,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsListTile(
      icon: Icon(
        iconData,
        color: isDark ? Colors.white : Colors.black,
        size: 24,
      ),
      trailing: Icon(
        AppIcons.chevronForward,
        color: isDark ? AppColors.lightTextSubtle : Colors.black,
        size: 26,
      ),
      onTap: onTap,
      child: Text(
        label,
        style: TextStyle(
          color: isDark ? Colors.white : AppColors.black,
          fontSize: 19,
          fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
    );
  }
}
