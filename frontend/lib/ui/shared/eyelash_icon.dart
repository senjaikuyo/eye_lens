import 'package:flutter/material.dart';

class EyelashIcon extends StatelessWidget {
  final bool isObscured;
  final VoidCallback onTap;
  final Color? color;

  const EyelashIcon({
    super.key,
    required this.isObscured,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor =
        color ?? (isDark ? Colors.white : const Color(0xFF1E1E1E));

    return Semantics(
      button: true,
      label: isObscured ? 'Show password' : 'Hide password',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(right: 18),
          child: Icon(
            isObscured ? Icons.visibility : Icons.visibility_off,
            color: effectiveColor,
            size: 24,
          ),
        ),
      ),
    );
  }
}
