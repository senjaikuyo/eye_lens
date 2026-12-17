import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Dialog konfirmasi sukses setelah kata sandi berhasil direset pada [ForgotPasswordScreen].
class ForgotPasswordSuccessDialog {
  const ForgotPasswordSuccessDialog._();

  static Future<void> show(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: AppColors.accentGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              strings.passwordResetSuccessTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.black,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.passwordResetSuccessMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFFCCCCCC)
                    : const Color(0xFF555555),
                fontSize: 18,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              key: const Key('backToLoginButton'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? Colors.white : AppColors.black,
                foregroundColor: isDark ? Colors.black : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: () => dialogContext.navigator.pop(),
              child: Text(
                strings.backToLogin,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
