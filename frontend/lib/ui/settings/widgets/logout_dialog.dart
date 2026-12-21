import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/login_screen.dart';

class LogoutDialog {
  static Future<void> show(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
  }) async {
    final results = await Connectivity().checkConnectivity();
    final isOnline = results.any((result) => result != ConnectivityResult.none);
    if (!context.mounted) return;
    if (!isOnline) {
      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            strings.logOutConfirmTitle,
            style: TextStyle(
              color: isDark ? Colors.white : AppColors.black,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            strings.logOutOfflineMessage,
            style: TextStyle(
              color: isDark ? const Color(0xFFCCCCCC) : const Color(0xFF555555),
              fontSize: 18,
              height: 1.4,
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                minimumSize: const Size(80, 48),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                strings.ok,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
      return;
    }
    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          strings.logOutConfirmTitle,
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.black,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          strings.logOutConfirmMessage,
          style: TextStyle(
            color: isDark ? const Color(0xFFCCCCCC) : const Color(0xFF555555),
            fontSize: 18,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              strings.cancel,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFFAAAAAA)
                    : const Color(0xFF777777),
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              minimumSize: const Size(80, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onPressed: () async {
              final authProvider = context.read<AuthProvider>();
              Navigator.of(dialogContext).pop();
              await AuthService().logout();
              // Hanya mengosongkan scope akun; data lokal tidak dihapus.
              await authProvider.clear();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                (route) => false,
              );
            },
            child: Text(
              strings.logOut,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
