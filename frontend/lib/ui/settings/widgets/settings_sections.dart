import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/settings/change_password_screen.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/faq_screen.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/ui/settings/widgets/language_selector_tile.dart';
import 'package:eye_lens/ui/settings/widgets/logout_dialog.dart';
import 'package:eye_lens/ui/settings/widgets/settings_auto_play_tile.dart';
import 'package:eye_lens/ui/settings/widgets/settings_email_tile.dart';
import 'package:eye_lens/ui/settings/widgets/settings_logout_tile.dart';
import 'package:eye_lens/ui/settings/widgets/settings_nav_tile.dart';
import 'package:eye_lens/ui/settings/widgets/theme_selector_tile.dart';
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

    final dividerColor = isHighContrast
        ? (isDark ? Colors.white : Colors.black)
        : (isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEDEDED));
    final dividerThickness = isHighContrast ? 1.5 : 0.8;
    final divider = Divider(
      color: dividerColor,
      thickness: dividerThickness,
      height: 1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        _buildHeader(context),
        const SizedBox(height: 24),
        SettingsEmailTile(
          emailLabel: strings.email,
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
        SettingsAutoPlayTile(
          value: settings.autoPlayAudio,
          isDark: isDark,
          isHighContrast: isHighContrast,
          title: strings.autoPlayAudio,
          subtitle: strings.autoPlayAudioSubtitle,
          semanticsLabel: strings.autoPlayAudioSemantics(
            settings.autoPlayAudio,
          ),
          onChanged: (v) => context.read<SettingsProvider>().setAutoPlayAudio(v),
        ),
        ThemeSelectorTile(
          isDark: isDark,
          isHighContrast: isHighContrast,
          strings: strings,
          selectedThemeMode: display.themeMode,
          onThemeSelected: display.setThemeMode,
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
        divider,
        SettingsNavTile(
          iconData: Icons.help_outline_rounded,
          label: strings.faq,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onTap: () => context.navigator.push(
            MaterialPageRoute(builder: (_) => const FaqScreen()),
          ),
        ),
        divider,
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

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFD9D9D9),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              onPressed: () => context.navigator.pop(),
              icon: Icon(
                Icons.arrow_back_rounded,
                color: isDark ? Colors.white : Colors.black,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              strings.settings,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.black,
                fontSize: 29,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
