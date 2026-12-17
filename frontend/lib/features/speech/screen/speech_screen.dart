import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/services/display_preferences_provider.dart';
import 'package:eye_lens/core/services/language_provider.dart';
import 'package:eye_lens/core/widgets/feedback_dialog.dart';
import 'package:eye_lens/features/appearance/screen/appearance_sheet.dart';
import 'package:eye_lens/features/camera/screen/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/features/image_area/logic/lens_selection_controller.dart';
import 'package:eye_lens/features/image_area/logic/lens_selection_helper.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/ocr/orientation/orientation_transform.dart';
import 'package:eye_lens/features/ocr/preprocessing/ocr_preprocessor.dart';
import 'package:eye_lens/features/settings/logic/settings_provider.dart';
import 'package:eye_lens/features/settings/screen/faq_screen.dart';
import 'package:eye_lens/features/settings/screen/settings_screen.dart';
import 'package:eye_lens/features/settings/screen/widgets/language_sheet.dart';
import 'package:eye_lens/features/speech/logic/auto_play_helper.dart';
import 'package:eye_lens/features/speech/logic/document_audio_player.dart';
import 'package:eye_lens/features/speech/logic/speech_back_navigation.dart';
import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';
import 'package:eye_lens/features/speech/logic/tts_voice_settings_launcher.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';
import 'package:eye_lens/features/speech/screen/widgets/audio_player_bar.dart';
import 'package:eye_lens/features/speech/screen/widgets/missing_voice_pack_banner.dart';
import 'package:eye_lens/features/speech/screen/widgets/speech_body_view.dart';
import 'package:eye_lens/features/speech/screen/widgets/speech_mode_toggle_button.dart';
import 'package:eye_lens/features/speech/screen/widgets/speech_top_action_bar.dart';

class SpeechScreen extends StatefulWidget {
  final String text;
  final bool hasImage;
  final Uint8List? imageBytes;
  final OcrResult? ocrResult;
  final DocumentAudioPlayer? audioPlayer;

  const SpeechScreen({
    super.key,
    this.text = 'yesterday\ntoday\ntomorrow',
    this.hasImage = false,
    this.imageBytes,
    this.ocrResult,
    this.audioPlayer,
  });

  @override
  State<SpeechScreen> createState() => _SpeechScreenState();
}

class _SpeechScreenState extends State<SpeechScreen>
    with WidgetsBindingObserver {
  static const String _speechLanguageModeKey = 'speech_language_mode';

  late bool _isTextView;
  final ValueNotifier<double> _fontSizeNotifier = ValueNotifier<double>(32.0);
  late final DocumentAudioPlayer _player;
  late final bool _ownsPlayer;
  late final Listenable _playerBarListenable;

  String _selectedLanguage = 'Auto'; // 'Auto', 'Indonesia', or 'English'
  bool _showMissingVoiceBanner = false;
  String _missingVoiceLanguageCode = TextLanguageDetector.englishCode;
  String _missingVoiceFallbackCode = TextLanguageDetector.indonesianCode;
  double _speed = 1.0;

  /// Dipakai khusus untuk `speakAlert`, pengecekan paket suara offline, serta
  /// fallback non-Android di dalam `DocumentAudioPlayer`.
  final TtsService _ttsService = TtsService();
  late final LensSelectionController _lensSelectionController;
  bool _isAppearanceSheetOpen = false;

  late String _currentFramedText;
  FormattedTextResult? _currentFramedFormattedResult;
  bool _hasTextInFrame = true;
  String _noTextAlertTitle = '';
  String _noTextAlertMessage = '';
  bool _showNoTextAlert = false;
  Timer? _noTextAlertDismissTimer;
  Uint8List? _displayImageBytes;
  OcrResult? _displayOcrResult;

  String get _activeText => _currentFramedText;

  String _currentUiLanguageCode() {
    final langProv = Provider.of<LanguageProvider>(context, listen: false);
    return langProv.isEnglish
        ? TextLanguageDetector.englishCode
        : TextLanguageDetector.indonesianCode;
  }

  void _onFrameChanging() {
    _player.cancelAndReset().ignore();
    _ttsService.resetDocumentLanguageContext();
  }

  void _onSelectionComputed(
    LensSelectionResult result,
    FrameChangeTrigger trigger,
  ) {
    if (!mounted) return;
    final strings = AppStrings.of(context);
    final alertTitle = result.validation.getAlertTitle(strings);
    final alertMessage = result.validation.getAlertInstruction(strings);

    final autoPlayEnabled = context.read<SettingsProvider>().autoPlayAudio;
    final decision = AutoPlayHelper.shouldAutoPlay(
      trigger: trigger,
      autoPlayEnabled: autoPlayEnabled,
      selectionResult: result,
    );

    final previousText = _currentFramedText;
    final alreadyActiveOnSameText =
        trigger == FrameChangeTrigger.initialLoad &&
        result.hasText &&
        previousText.trim().isNotEmpty &&
        result.text.trim() == previousText.trim() &&
        (_player.isPlayingNotifier.value || _player.isPreparingNotifier.value);

    setState(() {
      _hasTextInFrame = result.hasText;
      if (result.hasText) {
        _currentFramedText = result.text;
        _currentFramedFormattedResult = result.formattedResult;
        _dismissNoTextAlert();
      } else {
        _currentFramedText = '';
        _currentFramedFormattedResult = null;
        _noTextAlertTitle = alertTitle;
        _noTextAlertMessage = alertMessage;
      }
    });

    if (decision == AutoPlayDecision.alertNoText) {
      _player.cancelAndReset().ignore();
      _triggerNoTextAlert(title: alertTitle, message: alertMessage);
    } else if (result.hasText) {
      if (!alreadyActiveOnSameText) {
        _player
            .loadDocument(
              text: _activeText,
              formattedResult: _currentFramedFormattedResult,
              languageMode: _toTtsLanguageMode(_selectedLanguage),
              uiLanguageCode: _currentUiLanguageCode(),
              autoPlay: decision == AutoPlayDecision.speak,
              prewarm: true,
            )
            .ignore();
      }
    } else {
      _player.cancelAndReset().ignore();
    }
  }

  void _triggerNoTextAlert({required String title, required String message}) {
    _dismissNoTextAlert();
    _player.pauseForAlert().ignore();

    setState(() {
      _showNoTextAlert = true;
      _noTextAlertTitle = title;
      _noTextAlertMessage = message;
    });

    final fullSpokenText = '$title. $message';

    HapticFeedback.mediumImpact();
    SemanticsService.sendAnnouncement(
      View.of(context),
      fullSpokenText,
      TextDirection.ltr,
    );

    final uiLangCode = _currentUiLanguageCode();
    _ttsService.setUiLanguage(uiLangCode);
    _ttsService.speakAlert(fullSpokenText, languageCode: uiLangCode);

    _noTextAlertDismissTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _showNoTextAlert = false;
        });
      }
    });
  }

  void _dismissNoTextAlert() {
    _noTextAlertDismissTimer?.cancel();
    if (_showNoTextAlert) {
      setState(() {
        _showNoTextAlert = false;
      });
    }
  }

  void _showEmptyTextAlert() {
    final strings = AppStrings.of(context);
    final title = _noTextAlertTitle.isNotEmpty
        ? _noTextAlertTitle
        : strings.noTextFoundTitle;
    final msg = _noTextAlertMessage.isNotEmpty
        ? _noTextAlertMessage
        : strings.noTextFoundInstruction;
    _triggerNoTextAlert(title: title, message: msg);
  }

  void _handleSeekStart(double value) {
    _player.beginSeek();
  }

  void _handleSeekChanged(double value) {
    _player.updateSeekPreview(value);
  }

  Future<void> _handleSeekEnd(double value) async {
    await _player.commitSeek(value);
  }

  Future<void> _seekRelativeSeconds(int deltaSeconds) async {
    await _player.seekRelativeSeconds(deltaSeconds);
  }

  Future<void> _handleWordTap(int charIndex) async {
    await _player.seekToCharIndex(charIndex);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lensSelectionController = LensSelectionController();
    _fontSizeNotifier.value = Provider.of<DisplayPreferencesProvider>(
      context,
      listen: false,
    ).fontSize;
    // Riwayat dengan foto tidak menyimpan koordinat OCR, jadi dibuka dalam
    // mode teks (TTS langsung siap) dan foto dilihat lewat tombol toggle.
    _isTextView = widget.imageBytes == null
        ? !widget.hasImage
        : widget.ocrResult == null;

    _ownsPlayer = widget.audioPlayer == null;
    _player =
        widget.audioPlayer ?? DocumentAudioPlayer(fallbackTts: _ttsService);
    _playerBarListenable = Listenable.merge([
      _player.progressNotifier,
      _player.positionNotifier,
      _player.totalDurationNotifier,
      _player.isPlayingNotifier,
      _player.isPreparingNotifier,
      _player.prepareProgressNotifier,
      _player.activeLanguageCodeNotifier,
    ]);

    _currentFramedText = widget.text;
    _currentFramedFormattedResult = widget.ocrResult?.formattedResult;
    _hasTextInFrame = widget.text.trim().isNotEmpty;
    _displayImageBytes = widget.imageBytes;
    _displayOcrResult = widget.ocrResult;
    _prepareOrientedPreview();

    final uiLangCode = _currentUiLanguageCode();
    _player.activeLanguageCodeNotifier.value = uiLangCode;
    _ttsService.setUiLanguage(uiLangCode);
    _ttsService.setLanguageMode(TtsLanguageMode.auto);
    _ttsService.resetDocumentLanguageContext(resetMissingNotifications: true);

    _player.onMissingVoicePack = (String missingCode, String fallbackCode) {
      if (!mounted) return;
      setState(() {
        _missingVoiceLanguageCode = missingCode;
        _missingVoiceFallbackCode = fallbackCode;
        _showMissingVoiceBanner = true;
      });
    };

    _player.onError = (_) {
      if (!mounted) return;
      final message = AppStrings.of(context).isIndonesian
          ? 'Suara tidak tersedia. Periksa pengaturan suara di HP.'
          : 'Audio is unavailable. Check your phone sound settings.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
      );
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        TextDirection.ltr,
      );
    };

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadPersistedSpeechLanguageMode();
      if (!mounted) return;
      await _ttsService.refreshVoiceAvailability(resetNotifications: true);
      if (!mounted) return;
      await _player.setSpeed(_speed);
      if (!mounted) return;

      // Bila layar dibuka dalam mode gambar dengan overlay crop aktif,
      // `OcrImageOverlay` akan langsung memicu `_onSelectionComputed`.
      final willWaitForOverlaySelection =
          !_isTextView && _displayImageBytes != null;
      if (_hasTextInFrame && !willWaitForOverlaySelection) {
        await _player.loadDocument(
          text: _activeText,
          formattedResult: _currentFramedFormattedResult,
          languageMode: _toTtsLanguageMode(_selectedLanguage),
          uiLanguageCode: _currentUiLanguageCode(),
          autoPlay: _isTextView,
          prewarm: true,
        );
      }
    });
  }

  TtsLanguageMode _toTtsLanguageMode(String value) {
    switch (value) {
      case 'Indonesia':
        return TtsLanguageMode.indonesian;
      case 'English':
        return TtsLanguageMode.english;
      default:
        return TtsLanguageMode.auto;
    }
  }

  Future<void> _loadPersistedSpeechLanguageMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_speechLanguageModeKey);
      if (saved == 'Auto' || saved == 'Indonesia' || saved == 'English') {
        if (mounted && _selectedLanguage != saved) {
          setState(() {
            _selectedLanguage = saved!;
          });
        }
        _ttsService.setLanguageMode(_toTtsLanguageMode(saved!));
      } else {
        _ttsService.setLanguageMode(TtsLanguageMode.auto);
      }
    } catch (_) {
      _ttsService.setLanguageMode(TtsLanguageMode.auto);
    }
  }

  Future<void> _saveSpeechLanguageMode(String mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_speechLanguageModeKey, mode);
    } catch (_) {
      // Abaikan bila penyimpanan lokal tidak tersedia di lingkungan test.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshVoiceAvailabilityOnResume();
    }
  }

  Future<void> _refreshVoiceAvailabilityOnResume() async {
    await _ttsService.refreshVoiceAvailability(resetNotifications: true);
    if (!mounted) return;
    if (_showMissingVoiceBanner &&
        _ttsService.isLanguageVoiceAvailable(_missingVoiceLanguageCode)) {
      await _player.refreshVoicesAndInvalidateCache();
      if (!mounted) return;
      setState(() {
        _showMissingVoiceBanner = false;
      });
    }
  }

  Future<void> _handleDownloadVoiceTap() async {
    if (!mounted) return;
    final hasInternet = await TtsVoiceSettingsLauncher.hasInternetConnection();
    if (!mounted) return;

    if (!hasInternet) {
      final strings = AppStrings.of(context, listen: false);
      final shouldOpen = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.voiceDownloadOfflineTitle),
          content: Text(strings.voiceDownloadOfflineMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.closeLabel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(strings.openSettingsAnyway),
            ),
          ],
        ),
      );
      if (shouldOpen != true || !mounted) return;
    }

    await _launchVoiceDownloadSettings();
  }

  Future<void> _launchVoiceDownloadSettings() async {
    final result = await TtsVoiceSettingsLauncher.openVoiceDownloadSettings();
    if (!mounted) return;
    if (result == TtsSettingsLaunchResult.unsupported) {
      final strings = AppStrings.of(context, listen: false);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.voiceDownloadManualTitle),
          content: Text(strings.voiceDownloadManualMessage),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.closeLabel),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _prepareOrientedPreview() async {
    final bytes = widget.imageBytes;
    final result = widget.ocrResult;
    final degrees = result?.appliedOrientationRotation ?? 0;
    if (bytes == null || result == null || degrees == 0) return;

    try {
      final rotatedBytes = await OcrPreprocessor.rotate(bytes, degrees);
      if (!mounted) return;
      final rotatedResult = OrientationTransform.rotateResultForDisplay(
        result,
        degrees,
      );
      setState(() {
        _displayImageBytes = rotatedBytes;
        _displayOcrResult = rotatedResult;
        _lensSelectionController.resetToFullImage(rotatedResult.imageSize);
      });
    } catch (error) {
      debugPrint('[SpeechScreen] Preview rotation failed: $error');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _noTextAlertDismissTimer?.cancel();
    _player.onMissingVoicePack = null;
    _player.onError = null;
    if (_ownsPlayer) {
      _player.dispose().ignore();
    }
    _ttsService.stop();
    _fontSizeNotifier.dispose();
    _lensSelectionController.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (!_hasTextInFrame || _activeText.trim().isEmpty) {
      _showEmptyTextAlert();
      return;
    }
    _player.togglePlayPause().ignore();
  }

  void _onToggleTextView() {
    if (!_isTextView) {
      if (!_hasTextInFrame || _activeText.trim().isEmpty) {
        _showEmptyTextAlert();
        return;
      }
      setState(() {
        _isTextView = true;
      });
    } else {
      _closeAppearanceSheetIfOpen();
      setState(() {
        _isTextView = false;
      });
    }
  }

  void _closeAppearanceSheetIfOpen() {
    if (_isAppearanceSheetOpen && mounted) {
      Navigator.of(context).maybePop();
      _isAppearanceSheetOpen = false;
    }
  }

  void _onSpeedTap() {
    setState(() {
      if (_speed == 1.0) {
        _speed = 1.25;
      } else if (_speed == 1.25) {
        _speed = 1.5;
      } else if (_speed == 1.5) {
        _speed = 2.0;
      } else {
        _speed = 1.0;
      }
    });
    _player.setSpeed(_speed).ignore();
  }

  /// Apakah layar ini punya mode gambar yang bisa dituju.
  bool get _canShowImageMode => widget.imageBytes != null || widget.hasImage;

  /// Tombol back bertingkat.
  ///
  /// Dari mode teks pada layar bergambar, back kembali ke mode gambar dulu;
  /// bukan langsung menutup layar. Dari mode gambar, atau dari layar tanpa
  /// gambar (mis. dibuka dari riwayat), back langsung menutup layar.
  void _handleBackPressed() {
    final action = resolveSpeechBackAction(
      isTextView: _isTextView,
      hasImage: _canShowImageMode,
    );
    if (action == SpeechBackAction.switchToImage) {
      _closeAppearanceSheetIfOpen();
      setState(() {
        _isTextView = false;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<DisplayPreferencesProvider>();
    final isDark = themeProvider.isDark(context);
    final strings = AppStrings.of(context);
    _ttsService.setUiLanguage(
      strings.isIndonesian
          ? TextLanguageDetector.indonesianCode
          : TextLanguageDetector.englishCode,
    );
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final hasValidImage = widget.imageBytes != null || widget.hasImage;

    final backAction = resolveSpeechBackAction(
      isTextView: _isTextView,
      hasImage: hasValidImage,
    );
    return PopScope(
      canPop: backAction == SpeechBackAction.popScreen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackPressed();
      },
      child: Scaffold(
        backgroundColor: _isTextView
            ? (isDark ? AppColors.black : Colors.white)
            : AppColors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // MAIN BODY
            Positioned.fill(
              child: SpeechBodyView(
                isTextView: _isTextView,
                isDark: isDark,
                isHighContrast: themeProvider.isHighContrast,
                cursorColorEnabled: themeProvider.cursorColor,
                highlightColor: themeProvider.highlightColor,
                topPadding: topPadding,
                bottomPadding: bottomPadding,
                imageBytes: _displayImageBytes,
                ocrResult: _displayOcrResult,
                lensSelectionController: _lensSelectionController,
                onFrameChanging: _onFrameChanging,
                onSelectionComputed: _onSelectionComputed,
                activeText: _activeText,
                formattedResult: _currentFramedFormattedResult,
                fontSizeNotifier: _fontSizeNotifier,
                progressNotifier: _player.progressNotifier,
                currentCharIndexNotifier: _player.currentCharIndexNotifier,
                onProgressChanged: (val) {
                  _player.commitSeek(val).ignore();
                },
                onCharIndexChanged: (idx) {
                  _handleWordTap(idx).ignore();
                },
                onWordTap: (idx) {
                  _handleWordTap(idx).ignore();
                },
              ),
            ),

            // TOP ACTION BAR
            Positioned(
              top: topPadding + 10,
              left: 16,
              right: 16,
              child: SpeechTopActionBar(
                isDark: isDark,
                strings: strings,
                showAppearanceButton: _isTextView,
                onBackPressed: _handleBackPressed,
                onAppearancePressed: () {
                  _isAppearanceSheetOpen = true;
                  AppearanceBottomSheet.show(
                    context,
                    themeProvider: themeProvider,
                    strings: strings,
                    fontSize: _fontSizeNotifier.value,
                    onFontSizeChanged: (newSize) {
                      _fontSizeNotifier.value = newSize;
                    },
                    onFontSizeChangeEnd: (finalSize) {
                      _fontSizeNotifier.value = finalSize;
                      themeProvider.setFontSize(finalSize);
                    },
                  ).whenComplete(() {
                    _isAppearanceSheetOpen = false;
                  });
                },
                onSettingsTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const SettingsScreen(),
                    ),
                  );
                },
                onFeedbackTap: () {
                  FeedbackDialog.show(
                    context,
                    strings: strings,
                    isDark: isDark,
                  );
                },
                onFaqTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const FaqScreen()),
                  );
                },
              ),
            ),

            // FLOATING MODE TOGGLE BUTTON
            if (hasValidImage)
              Positioned(
                right: 20,
                bottom: bottomPadding + 148,
                child: SpeechModeToggleButton(
                  isTextView: _isTextView,
                  onToggle: _onToggleTextView,
                ),
              ),

            // BANNER INFO PAKET SUARA OFFLINE BELUM TERPASANG (NON-INTRUSIF)
            MissingVoicePackBanner(
              isVisible: _showMissingVoiceBanner && !_showNoTextAlert,
              isDark: isDark,
              isHighContrast: themeProvider.isHighContrast,
              topOffset: topPadding + 68,
              strings: strings,
              missingLanguageCode: _missingVoiceLanguageCode,
              fallbackLanguageCode: _missingVoiceFallbackCode,
              onDownloadTap: _handleDownloadVoiceTap,
              onDismiss: () {
                setState(() {
                  _showMissingVoiceBanner = false;
                });
              },
            ),

            // ALERT BANNER JIKA TANPA TEKS DI DALAM BINGKAI
            NoTextAlertBanner(
              isVisible: _showNoTextAlert,
              title: _noTextAlertTitle,
              message: _noTextAlertMessage,
              bottomPadding: bottomPadding + 140,
              onClose: _dismissNoTextAlert,
            ),

            // BOTTOM AUDIO PLAYER CONTROLS
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: _playerBarListenable,
                builder: (context, _) {
                  return AudioPlayerBar(
                    isTextView: _isTextView,
                    isDark: isDark,
                    cursorColorEnabled: themeProvider.cursorColor,
                    highlightColor: themeProvider.highlightColor,
                    progress: _player.progressNotifier.value,
                    currentPosition: _player.positionNotifier.value,
                    totalDuration: _player.totalDurationNotifier.value,
                    isPreparing: _player.isPreparingNotifier.value,
                    prepareProgress: _player.prepareProgressNotifier.value,
                    onSeekStart: _handleSeekStart,
                    onSeekChanged: _handleSeekChanged,
                    onSeekEnd: _handleSeekEnd,
                    selectedLanguage: _selectedLanguage,
                    activeLanguageCode:
                        _player.activeLanguageCodeNotifier.value,
                    onLanguageTap: () {
                      LanguageBottomSheet.show(
                        context,
                        strings: strings,
                        isDark: isDark,
                        selectedLanguage: _selectedLanguage,
                        indonesianVoiceAvailable: _ttsService
                            .isLanguageVoiceAvailable(
                              TextLanguageDetector.indonesianCode,
                            ),
                        englishVoiceAvailable: _ttsService
                            .isLanguageVoiceAvailable(
                              TextLanguageDetector.englishCode,
                            ),
                        onDownloadVoiceTap: _handleDownloadVoiceTap,
                        onLanguageSelected: (lang) async {
                          final wasPlaying = _player.isPlayingNotifier.value;
                          final currentChar =
                              _player.currentCharIndexNotifier.value;
                          setState(() {
                            _selectedLanguage = lang;
                            _showMissingVoiceBanner = false;
                          });
                          await _saveSpeechLanguageMode(lang);
                          if (!mounted) return;
                          final mode = _toTtsLanguageMode(lang);
                          _ttsService.setLanguageMode(mode);
                          _ttsService.resetDocumentLanguageContext(
                            resetMissingNotifications: true,
                          );
                          if (mode != TtsLanguageMode.auto) {
                            final langCode = mode == TtsLanguageMode.english
                                ? TextLanguageDetector.englishCode
                                : TextLanguageDetector.indonesianCode;
                            if (!_ttsService.isLanguageVoiceAvailable(
                              langCode,
                            )) {
                              final fallback =
                                  langCode == TextLanguageDetector.englishCode
                                  ? TextLanguageDetector.indonesianCode
                                  : TextLanguageDetector.englishCode;
                              if (mounted) {
                                setState(() {
                                  _missingVoiceLanguageCode = langCode;
                                  _missingVoiceFallbackCode = fallback;
                                  _showMissingVoiceBanner = true;
                                });
                              }
                            }
                          }
                          if (_hasTextInFrame &&
                              _activeText.trim().isNotEmpty) {
                            await _player.loadDocument(
                              text: _activeText,
                              formattedResult: _currentFramedFormattedResult,
                              languageMode: mode,
                              uiLanguageCode: _currentUiLanguageCode(),
                              autoPlay: wasPlaying,
                              prewarm: true,
                              initialCharIndex: currentChar,
                            );
                          }
                        },
                      );
                    },
                    onRewind: () {
                      _seekRelativeSeconds(-10);
                    },
                    isPlaying: _player.isPlayingNotifier.value,
                    onPlayPause: _togglePlayPause,
                    onForward: () {
                      _seekRelativeSeconds(10);
                    },
                    speed: _speed,
                    onSpeedTap: _onSpeedTap,
                    bottomPadding: bottomPadding,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
