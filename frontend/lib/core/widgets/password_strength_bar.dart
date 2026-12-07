import 'package:flutter/material.dart';

import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/utils/password_validator.dart';

/// Bar kekuatan kata sandi yang dihitung ulang setiap kali teks berubah.
///
/// Nilai berasal dari [PasswordValidator.calculateStrength] (0.0 sampai 1.0),
/// lalu ditampilkan sebagai progress bar dan persentase. Input kosong
/// dikembalikan sebagai widget kosong agar tidak ada pembagian nol.
class PasswordStrengthBar extends StatelessWidget {
  final String password;
  final AppStrings strings;
  final bool isDark;

  const PasswordStrengthBar({
    super.key,
    required this.password,
    required this.strings,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();

    final strength = PasswordValidator.calculateStrength(password);
    final percent = (strength * 100).round();

    String label = strings.passwordStrengthWeak;
    Color color = Colors.red;

    if (strength > 0.6) {
      label = strings.passwordStrengthStrong;
      color = Colors.green;
    } else if (strength > 0.3) {
      label = strings.passwordStrengthMedium;
      color = Colors.orange;
    }

    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: strength,
              color: color,
              backgroundColor: isDark
                  ? const Color(0xFF333333)
                  : const Color(0xFFE5E7EB),
              minHeight: 6,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '${strings.passwordStrengthLabel}: $label ($percent%)',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
