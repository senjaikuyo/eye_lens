import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/services/speech/document_audio_player.dart';
import 'package:eye_lens/services/speech/speech_back_navigation.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/ui/speech/speech_controller.dart';
import 'package:eye_lens/ui/speech/widgets/speech_screen_content.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar hasil pindaian: gambar OCR / teks terformat & pemutar TTS.
/// Alur Baca Suara (Langkah 1/4): [SpeechScreen] *(di sini)* -> [DocumentAudioPlayer] -> [TtsSegmentPlanner] -> [TtsService].
class SpeechScreen extends StatefulWidget {
  final String text;
  final bool hasImage;
  final Uint8List? imageBytes;
  final OcrResult? ocrResult;

  /// Mesin OCR hasil ini; null bila tidak diketahui (mis. dari riwayat),
  /// badge tidak ditampilkan.
  final bool? usedOnlineOcr;
  final DocumentAudioPlayer? audioPlayer;

  const SpeechScreen({
    super.key,
    this.text = 'yesterday\ntoday\ntomorrow',
    this.hasImage = false,
    this.imageBytes,
    this.ocrResult,
    this.usedOnlineOcr,
    this.audioPlayer,
  });

  @override
  State<SpeechScreen> createState() => _SpeechScreenState();
}

class _SpeechScreenState extends State<SpeechScreen>
    with WidgetsBindingObserver {
  late final SpeechController _ctrl;
  bool _sheetOpen = false;

  String get _uiLang => context.read<LanguageProvider>().isEnglish
      ? TextLanguageDetector.englishCode
      : TextLanguageDetector.indonesianCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ctrl =
        SpeechController(
            initialText: widget.text,
            hasImage: widget.hasImage,
            imageBytes: widget.imageBytes,
            ocrResult: widget.ocrResult,
            initialFontSize: context
                .read<DisplayPreferencesProvider>()
                .fontSize,
            initialUiLanguageCode: _uiLang,
            audioPlayer: widget.audioPlayer,
          )
          ..onAnnounce = _announce
          ..onAudioError = _showAudioError;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _ctrl.initializePostFrame(
          uiLanguageCode: _uiLang,
          autoPlayEnabled: context.read<SettingsProvider>().autoPlayAudio,
        );
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _ctrl.refreshVoicesOnResume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    super.dispose();
  }

  void _announce(String t) {
    if (mounted)
      SemanticsService.sendAnnouncement(View.of(context), t, TextDirection.ltr);
  }

  void _showAudioError() {
    if (!mounted) return;
    final msg = AppStrings.of(context).isIndonesian
        ? 'Suara tidak tersedia. Periksa pengaturan suara di HP.'
        : 'Audio is unavailable. Check your phone sound settings.';
    context.showSnack(msg, duration: const Duration(seconds: 6));
    _announce(msg);
  }

  void _handleBack() {
    if (_ctrl.backAction != SpeechBackAction.switchToImage)
      return context.navigator.pop();
    if (_sheetOpen) context.navigator.maybePop();
    _sheetOpen = false;
    _ctrl.switchToImageView();
  }

  @override
  Widget build(BuildContext context) {
    final display = context.watch<DisplayPreferencesProvider>();
    final isDark = display.isDark(context);
    final strings = AppStrings.of(context);
    final uiLang = strings.isIndonesian
        ? TextLanguageDetector.indonesianCode
        : TextLanguageDetector.englishCode;
    _ctrl.ttsService.setUiLanguage(uiLang);
    return ListenableBuilder(
      listenable: _ctrl,
      builder: (_, _) => PopScope(
        canPop: _ctrl.backAction == SpeechBackAction.popScreen,
        onPopInvokedWithResult: (didPop, _) => didPop ? null : _handleBack(),
        child: Scaffold(
          backgroundColor: _ctrl.isTextView
              ? (isDark ? AppColors.black : Colors.white)
              : AppColors.black,
          body: SpeechScreenContent(
            controller: _ctrl,
            display: display,
            strings: strings,
            isDark: isDark,
            uiLanguageCode: uiLang,
            onBackPressed: _handleBack,
            usedOnlineOcr: widget.usedOnlineOcr,
            onAppearanceOpened: () => _sheetOpen = true,
            // Sheet sudah tertutup saat callback ini dipanggil; jangan
            // maybePop lagi, itu memicu PopScope -> _handleBack ->
            // switchToImageView (bug balik ke gambar).
            onAppearanceClosed: () => _sheetOpen = false,
          ),
        ),
      ),
    );
  }
}
