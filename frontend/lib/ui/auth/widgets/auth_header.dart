import 'package:flutter/material.dart';

/// Header logo untuk layar auth.
/// Dipakai oleh: [LoginScreen], [RegisterScreen].
class AuthHeader extends StatelessWidget {
  final bool isDark;

  const AuthHeader({
    super.key,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 30),
        const SizedBox(height: 20),
        Center(
          child: Image.asset(
            'assets/images/logo.png',
            width: 140,
            color: isDark ? Colors.white : null,
            fit: BoxFit.contain,
          ),
        ),
      ],
    );
  }
}
