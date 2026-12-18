import 'package:flutter/material.dart';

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
      width: 44,
      height: 44,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(Icons.arrow_back_rounded, color: color, size: 24),
      ),
    );
  }
}
