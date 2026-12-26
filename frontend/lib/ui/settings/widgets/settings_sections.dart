import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_design_tokens.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/settings/change_password_screen.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/ui/settings/widgets/appearance/high_contrast_tile.dart';
import 'package:eye_lens/ui/settings/widgets/language_selector_tile.dart';
import 'package:eye_lens/ui/settings/widgets/logout_dialog.dart';
import 'package:eye_lens/ui/settings/widgets/settings_auto_play_tile.dart';
import 'package:eye_lens/ui/settings/widgets/settings_email_tile.dart';
import 'package:eye_lens/ui/settings/widgets/settings_logout_tile.dart';
import 'package:eye_lens/ui/settings/widgets/settings_nav_tile.dart';
import 'package:eye_lens/ui/settings/widgets/theme_selector_tile.dart';
import 'package:eye_lens/ui/shared/app_back_button.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Header dan seluruh daftar item pengaturan pada [SettingsScreen].
class SettingsSections extends StatelessWidget {
  final String email;
  final bool isDark;
  final bool isHighContrast;
  final AppStrings strings;

  const SettingsSections({
    super.key,
    required this.email,
    required this.isDark,
    required this.isHighContrast,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final display = context.watch<DisplayPreferencesProvider>();
    final language = context.watch<LanguageProvider>();
    final settings = context.watch<SettingsProvider>();

    final palette = ControlPalette(
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    // Garis pembagi mulai dari teks baris (padding 20 + ikon 24 + jarak
    // 16), bukan full selebar layar.
    final divider = Divider(
      color: palette.divider,
      thickness: palette.dividerThickness,
      height: 1,
      indent: 60,
      endIndent: 20,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.sm),
        _buildHeader(context),
        const SizedBox(height: 24),
        _sectionHeader(strings.sectionAccount),
        SettingsEmailTile(
          email: email,
          isDark: isDark,
          isHighContrast: isHighContrast,
        ),
        const SizedBox(height: 14),
        divider,
        SettingsNavTile(
          iconData: Icons.lock_outline_rounded,
          label: strings.changePassword,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onTap: () => context.navigator.push(
            MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
          ),
        ),
        divider,
        _sectionHeader(strings.appearance),
        ThemeSelectorTile(
          isDark: isDark,
          isHighContrast: isHighContrast,
          strings: strings,
          selectedThemeMode: display.themeMode,
          onThemeSelected: display.setThemeMode,
        ),
        divider,
        HighContrastTile(
          isDark: isDark,
          isHighContrast: display.isHighContrast,
          label: strings.highContrast,
          onToggle: () => display.toggleHighContrast(!display.isHighContrast),
        ),
        divider,
        LanguageSelectorTile(
          isDark: isDark,
          isHighContrast: isHighContrast,
          strings: strings,
          selectedLanguage: language.language,
          onLanguageSelected: (lang) =>
              context.read<LanguageProvider>().setLanguage(lang),
        ),
        
         _sectionHeader('Mode Pembacaan'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: Icon(
            Icons.document_scanner_outlined,
            color: isDark ? Colors.white : AppColors.black,
          ),
          title: Text(
            'Mode OCR',
            style: TextStyle(
              color: isDark ? Colors.white : AppColors.black,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            settings.modePembacaan == 'offline'
                ? 'Menggunakan OCR lokal tanpa internet'
                : 'Menggunakan OCR online dengan fallback offline',
            style: TextStyle(
              color: palette.muted,
            ),
          ),
          trailing: DropdownButton<String>(
            value: ['offline', 'otomatis'].contains(
              settings.modePembacaan,
            )
                ? settings.modePembacaan
                : 'offline',
            underline: const SizedBox.shrink(),
            dropdownColor: isDark ? AppColors.black : Colors.white,
            style: TextStyle(
              color: isDark ? Colors.white : AppColors.black,
              fontSize: 14,
            ),
            items: const [
              DropdownMenuItem(
                value: 'offline',
                child: Text('Offline'),
              ),
              DropdownMenuItem(
                value: 'otomatis',
                child: Text('Otomatis'),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                context
                    .read<SettingsProvider>()
                    .setModePembacaan(value);
              }
            },
          ),
        ),

        _sectionHeader(strings.sectionSound),
        SettingsAutoPlayTile(
          value: settings.autoPlayAudio,
          isDark: isDark,
          isHighContrast: isHighContrast,
          title: strings.autoPlayAudio,
          subtitle: strings.autoPlayAudioSubtitle,
          semanticsLabel: strings.autoPlayAudioSemantics(
            settings.autoPlayAudio,
          ),
          onChanged: (v) =>
              context.read<SettingsProvider>().setAutoPlayAudio(v),
        ),
        _sectionHeader(strings.sectionOther),
        SettingsNavTile(
          iconData: Icons.info_outline_rounded,
          label: strings.about,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onTap: () => showAboutDialog(
            context: context,
            applicationName: 'Eye Lens',
            applicationVersion: '1.0.0',
            applicationLegalese: '© 2026 EyeLens Inc.',
          ),
        ),
        divider,
        SettingsLogoutTile(
          isDark: isDark,
          label: strings.logOut,
          onTap: () =>
              LogoutDialog.show(context, strings: strings, isDark: isDark),
        ),
        const SizedBox(height: 36),
      ],
    );
  }


  Widget _sectionHeader(String label) {
    final palette = ControlPalette(isDark: isDark, isHighContrast: isHighContrast);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          color: palette.muted,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          AppBackButton(
            onPressed: () => context.navigator.pop(),
            color: isDark ? Colors.white : Colors.black,
            tooltip: strings.back,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              strings.settings,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.pageTitle(
                isDark ? Colors.white : AppColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
