import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';

/// Alamat email akun, langsung di bawah header AKUN tanpa label "Email".
class SettingsEmailTile extends StatelessWidget {
  final String email;
  final bool isDark;
  final bool isHighContrast;

  const SettingsEmailTile({
    super.key,
    required this.email,
    required this.isDark,
    required this.isHighContrast,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Text(
        email,
        style: TextStyle(
          color: isDark ? Colors.white : AppColors.black,
          fontSize: 19,
          fontWeight: isHighContrast ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    );
  }
}
