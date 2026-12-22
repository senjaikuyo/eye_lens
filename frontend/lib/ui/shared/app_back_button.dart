import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';

/// Tombol panah kembali polos tanpa bulatan latar agar konsisten di semua
/// halaman.
class AppBackButton extends StatelessWidget {
  final VoidCallback onPressed;
  final Color color;
  final String? tooltip;

  const AppBackButton({
    super.key,
    required this.onPressed,
    required this.color,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppSpacing.touchTarget,
      height: AppSpacing.touchTarget,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(AppIcons.back, color: color, size: 24),
      ),
    );
  }
}
