import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/services/speech/tts_voice_settings_launcher.dart';
import 'package:eye_lens/ui/feedback/feedback_dialog.dart';
import 'package:eye_lens/ui/scanner/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/faq_screen.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/ui/settings/settings_screen.dart';
import 'package:eye_lens/ui/settings/widgets/appearance/appearance_sheet.dart';
import 'package:eye_lens/ui/settings/widgets/language_sheet.dart';
import 'package:eye_lens/ui/speech/speech_controller.dart';
import 'package:eye_lens/ui/speech/widgets/audio_player_bar.dart';
import 'package:eye_lens/ui/speech/widgets/missing_voice_pack_banner.dart';
import 'package:eye_lens/ui/speech/widgets/ocr_engine_badge.dart';
import 'package:eye_lens/ui/speech/widgets/speech_body_view.dart';
import 'package:eye_lens/ui/speech/widgets/speech_mode_toggle_button.dart';
import 'package:eye_lens/ui/speech/widgets/speech_top_action_bar.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Susunan tumpukan UI body, action bar, banner, dan audio player bar
/// untuk [SpeechScreen].
class SpeechScreenContent extends StatelessWidget {
  final SpeechController controller;
  final DisplayPreferencesProvider display;
  final AppStrings strings;
  final bool isDark;
  final String uiLanguageCode;
  final VoidCallback onBackPressed;
  final VoidCallback onAppearanceOpened;
  final VoidCallback onAppearanceClosed;
  final bool? usedOnlineOcr;

  const SpeechScreenContent({
    super.key,
    required this.controller,
    required this.display,
    required this.strings,
    required this.isDark,
    required this.uiLanguageCode,
    required this.onBackPressed,
    required this.onAppearanceOpened,
    required this.onAppearanceClosed,
    this.usedOnlineOcr,
  });

  Future<void> _handleDownloadVoiceTap(BuildContext context) async {
    final hasInternet = await TtsVoiceSettingsLauncher.hasInternetConnection();
    if (!context.mounted) return;

    if (!hasInternet) {
      final shouldOpen = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(strings.voiceDownloadOfflineTitle),
          content: Text(strings.voiceDownloadOfflineMessage),
          actions: [
            TextButton(
              onPressed: () => ctx.navigator.pop(false),
              child: Text(strings.closeLabel),
            ),
            ElevatedButton(
              onPressed: () => ctx.navigator.pop(true),
              child: Text(strings.openSettingsAnyway),
            ),
          ],
        ),
      );
      if (shouldOpen != true || !context.mounted) return;
    }

    final result = await TtsVoiceSettingsLauncher.openVoiceDownloadSettings();
    if (!context.mounted || result != TtsSettingsLaunchResult.unsupported) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.voiceDownloadManualTitle),
        content: Text(strings.voiceDownloadManualMessage),
        actions: [
          ElevatedButton(
            onPressed: () => ctx.navigator.pop(),
            child: Text(strings.closeLabel),
          ),
        ],
      ),
    );
  }

  void _openAppearanceSheet(BuildContext context) {
    final wasTextView = controller.isTextView;
    onAppearanceOpened();
    AppearanceBottomSheet.show(
      context,
      themeProvider: display,
      strings: strings,
      fontSize: controller.fontSizeNotifier.value,
      onFontSizeChanged: (size) => controller.fontSizeNotifier.value = size,
      onFontSizeChangeEnd: (size) {
        controller.fontSizeNotifier.value = size;
        display.setFontSize(size);
      },
    ).whenComplete(() {
      // Ketukan di area kosong luar sheet hanya menutup sheet; mode
      // tampilan harus kembali seperti sebelum sheet dibuka.
      if (wasTextView) controller.switchToTextView();
      onAppearanceClosed();
    });
  }

  void _openLanguageSheet(BuildContext context) {
    LanguageBottomSheet.show(
      context,
      strings: strings,
      isDark: isDark,
      selectedLanguage: controller.selectedLanguageLabel,
      indonesianVoiceAvailable: controller.ttsService.isLanguageVoiceAvailable(
        TextLanguageDetector.indonesianCode,
      ),
      englishVoiceAvailable: controller.ttsService.isLanguageVoiceAvailable(
        TextLanguageDetector.englishCode,
      ),
      onDownloadVoiceTap: () => _handleDownloadVoiceTap(context),
      onLanguageSelected: (lang) =>
          controller.selectLanguage(lang, uiLanguageCode: uiLanguageCode),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = context.mediaQuery.padding;
    final player = controller.player;

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: SpeechBodyView(
            isTextView: controller.isTextView,
            isDark: isDark,
            isHighContrast: display.isHighContrast,
            cursorColorEnabled: display.cursorColor,
            highlightColor: display.highlightColor,
            topPadding: padding.top,
            bottomPadding: padding.bottom,
            imageBytes: controller.displayImageBytes,
            ocrResult: controller.displayOcrResult,
            lensSelectionController: controller.lensSelectionController,
            onFrameChanging: controller.onFrameChanging,
            onSelectionComputed: (res, trigger) =>
                controller.onSelectionComputed(
                  res,
                  trigger,
                  strings: strings,
                  autoPlayEnabled: context
                      .read<SettingsProvider>()
                      .autoPlayAudio,
                  uiLanguageCode: uiLanguageCode,
                ),
            activeText: controller.activeText,
            formattedResult: controller.formattedResult,
            fontSizeNotifier: controller.fontSizeNotifier,
            progressNotifier: player.progressNotifier,
            currentCharIndexNotifier: player.currentCharIndexNotifier,
            onProgressChanged: (v) => player.commitSeek(v).ignore(),
            onCharIndexChanged: (i) => player.seekToCharIndex(i).ignore(),
            onWordTap: (i) => player.seekToCharIndex(i).ignore(),
          ),
        ),
        Positioned(
          top: padding.top + 10,
          left: 16,
          right: 16,
          child: SpeechTopActionBar(
            isDark: isDark,
            strings: strings,
            showAppearanceButton: controller.isTextView,
            onBackPressed: onBackPressed,
            onAppearancePressed: () => _openAppearanceSheet(context),
            onSettingsTap: () => context.navigator.push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            onFeedbackTap: () => FeedbackDialog.show(
              context,
              strings: strings,
              isDark: isDark,
            ),
            onFaqTap: () => context.navigator.push(
              MaterialPageRoute(builder: (_) => const FaqScreen()),
            ),
          ),
        ),
        if (usedOnlineOcr != null)
          Positioned(
            top: padding.top + 72,
            left: 16,
            child: OcrEngineBadge(
              usedOnlineOcr: usedOnlineOcr!,
              isDark: isDark || !controller.isTextView,
              strings: strings,
            ),
          ),
        if (controller.canShowImageMode)
          Positioned(
            right: 20,
            bottom: padding.bottom + 148,
            child: SpeechModeToggleButton(
              isTextView: controller.isTextView,
              onToggle: () {
                final switchedToImage = controller.toggleViewMode(
                  strings,
                  uiLanguageCode,
                );
                if (switchedToImage) onAppearanceClosed();
              },
            ),
          ),
        MissingVoicePackBanner(
          isVisible: controller.showMissingVoiceBanner,
          isDark: isDark,
          isHighContrast: display.isHighContrast,
          topOffset: padding.top + 68,
          strings: strings,
          missingLanguageCode: controller.missingVoiceCode,
          fallbackLanguageCode: controller.missingVoiceFallback,
          onDownloadTap: () => _handleDownloadVoiceTap(context),
          onDismiss: controller.dismissMissingVoiceBanner,
        ),
        NoTextAlertBanner(
          isVisible: controller.showNoTextAlert,
          title: controller.noTextTitle,
          message: controller.noTextMessage,
          bottomPadding: padding.bottom + 140,
          onClose: controller.dismissNoTextAlert,
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedBuilder(
            animation: controller.playerBarListenable,
            builder: (_, _) => AudioPlayerBar(
              isTextView: controller.isTextView,
              isDark: isDark,
              cursorColorEnabled: display.cursorColor,
              highlightColor: display.highlightColor,
              progress: player.progressNotifier.value,
              currentPosition: player.positionNotifier.value,
              totalDuration: player.totalDurationNotifier.value,
              isPreparing: player.isPreparingNotifier.value,
              prepareProgress: player.prepareProgressNotifier.value,
              onSeekStart: (_) => player.beginSeek(),
              onSeekChanged: player.updateSeekPreview,
              onSeekEnd: player.commitSeek,
              selectedLanguage: controller.selectedLanguageLabel,
              activeLanguageCode: player.activeLanguageCodeNotifier.value,
              onLanguageTap: () => _openLanguageSheet(context),
              onRewind: () => player.seekRelativeSeconds(-10),
              isPlaying: player.isPlayingNotifier.value,
              onPlayPause: () =>
                  controller.togglePlayPause(strings, uiLanguageCode),
              onForward: () => player.seekRelativeSeconds(10),
              speed: controller.speed,
              onSpeedTap: controller.cycleSpeed,
              bottomPadding: padding.bottom,
            ),
          ),
        ),
      ],
    );
  }
}
