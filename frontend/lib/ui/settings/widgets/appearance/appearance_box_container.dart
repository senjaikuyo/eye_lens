import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';

/// Kotak pembungkus unit pengaturan pada bottom sheet tampilan.
///
/// Bila [onTap] diberikan, seluruh kotak (termasuk padding di sekeliling isi)
/// menjadi area sentuh yang dapat ditekan. Bila tidak, kotak hanya dekorasi.
class AppearanceBoxContainer extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback? onTap;

  const AppearanceBoxContainer({
    super.key,
    required this.child,
    required this.isDark,
    required this.isHighContrast,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final decorated = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF282828) : const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighContrast
              ? (isDark ? Colors.white : Colors.black)
              : (isDark ? const Color(0xFF3E3E3E) : AppColors.lightCardBorder),
          width: isHighContrast ? 1.8 : 1.0,
        ),
      ),
      child: child,
    );

    if (onTap == null) return decorated;

    // Material transparan + InkWell memberi feedback ketukan di seluruh area,
    // sementara Container tetap menjaga padding dan dekorasi yang sama.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: decorated,
      ),
    );
  }
}
