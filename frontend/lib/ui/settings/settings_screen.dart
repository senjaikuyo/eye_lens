import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/widgets/settings_sections.dart';

/// Layar pengaturan utama akun, tampilan, audio, bahasa, dan bantuan.
///
/// Alur Pengaturan & Sinkronisasi (Langkah 1 dari 5):
/// 1. [SettingsScreen] *(di sini)* — tampilan pengaturan pengguna
/// 2. [SettingsProvider] / [DisplayPreferencesProvider] / [LanguageProvider]
/// 3. [PengaturanService] — catat perubahan
/// 4. [DatabaseHelper] — simpan lokal SQLite
/// 5. [SyncService] — sinkronisasi ke backend
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AuthProvider>().validateSession();
      } catch (_) {}
    });
  }

  String _resolveEmail(BuildContext context) {
    try {
      return context.watch<AuthProvider>().email ?? '-';
    } catch (_) {
      return '-';
    }
  }

  @override
  Widget build(BuildContext context) {
    final display = context.watch<DisplayPreferencesProvider>();
    final isDark = display.isDark(context);

    return Scaffold(
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: SettingsSections(
            email: _resolveEmail(context),
            isDark: isDark,
            isHighContrast: display.isHighContrast,
            strings: AppStrings.of(context),
          ),
        ),
      ),
    );
  }
}
