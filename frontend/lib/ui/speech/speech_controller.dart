import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/lens_selection_helper.dart';
import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';
import 'package:eye_lens/services/ocr/orientation_transform.dart';
import 'package:eye_lens/services/speech/auto_play_helper.dart';
import 'package:eye_lens/services/speech/document_audio_player.dart';
import 'package:eye_lens/services/speech/speech_back_navigation.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/services/speech/tts_service.dart';
import 'package:eye_lens/ui/speech/lens_selection_controller.dart';

/// Mode tampilan layar hasil baca: gambar OCR atau teks terformat.
enum SpeechViewMode { image, text }

/// Status banner alert pada [SpeechScreen].
enum SpeechAlertStatus { none, noText, missingVoice }

/// Controller state & alur interaksi [SpeechScreen] (playback, bahasa, seleksi,
/// kecepatan baca, & alert).
///
/// Alur Baca Suara / TTS (Langkah 1 dari 4):
/// 1. [SpeechScreen] / [SpeechController] *(di sini)* — state layar & aksi user
/// 2. [DocumentAudioPlayer] — koordinasi sintesis & pemutaran audio dokumen
/// 3. [TtsSegmentPlanner] — pecah teks menjadi segmen kalimat + jeda
/// 4. [TtsAudioSynthesizer] / [TtsService] — sintesis WAV / fallback TTS
class SpeechController extends ChangeNotifier {
  static const String _speechLanguageModeKey = 'speech_language_mode';
  static const String _speechSpeedKey = 'speech_speed';

  final TtsService ttsService = TtsService();
  final LensSelectionController lensSelectionController =
      LensSelectionController();
  final ValueNotifier<double> fontSizeNotifier;
  late final DocumentAudioPlayer player;
  late final bool _ownsPlayer;
  late final Listenable playerBarListenable;

  final bool canShowImageMode;
  SpeechViewMode _viewMode;
  SpeechAlertStatus _alertStatus = SpeechAlertStatus.none;
  TtsLanguageMode _languageMode = TtsLanguageMode.auto;
  double _speed = 1.0;

  String _currentFramedText;
  FormattedTextResult? _currentFramedFormattedResult;
  bool _hasTextInFrame;
  Uint8List? _displayImageBytes;
  OcrResult? _displayOcrResult;

  String _noTextTitle = '';
  String _noTextMessage = '';
  String _missingVoiceCode = TextLanguageDetector.englishCode;
  String _missingVoiceFallback = TextLanguageDetector.indonesianCode;
  Timer? _noTextTimer;
  bool _disposed = false;

  void Function()? onAudioError;
  void Function(String text)? onAnnounce;

  SpeechController({
    required String initialText,
    required bool hasImage,
    required Uint8List? imageBytes,
    required OcrResult? ocrResult,
    required double initialFontSize,
    required String initialUiLanguageCode,
    DocumentAudioPlayer? audioPlayer,
  }) : canShowImageMode = imageBytes != null || hasImage,
       // Riwayat dengan foto tidak menyimpan koordinat OCR, jadi dibuka dalam
       // mode teks (TTS langsung siap) dan foto dilihat lewat tombol toggle.
       _viewMode = (imageBytes == null ? !hasImage : ocrResult == null)
           ? SpeechViewMode.text
           : SpeechViewMode.image,
       fontSizeNotifier = ValueNotifier<double>(initialFontSize),
       _currentFramedText = initialText,
       _currentFramedFormattedResult = ocrResult?.formattedResult,
       _hasTextInFrame = initialText.trim().isNotEmpty,
       _displayImageBytes = imageBytes,
       _displayOcrResult = ocrResult {
    _ownsPlayer = audioPlayer == null;
    player = audioPlayer ?? DocumentAudioPlayer(fallbackTts: ttsService);
    playerBarListenable = Listenable.merge([
      player.progressNotifier,
      player.positionNotifier,
      player.totalDurationNotifier,
      player.isPlayingNotifier,
      player.isPreparingNotifier,
      player.prepareProgressNotifier,
      player.activeLanguageCodeNotifier,
    ]);

    _setupInitialAudio(initialUiLanguageCode);
    _prepareOrientedPreview(imageBytes, ocrResult);
  }

  SpeechViewMode get viewMode => _viewMode;
  bool get isTextView => _viewMode == SpeechViewMode.text;
  SpeechAlertStatus get alertStatus => _alertStatus;
  bool get showNoTextAlert => _alertStatus == SpeechAlertStatus.noText;
  bool get showMissingVoiceBanner =>
      _alertStatus == SpeechAlertStatus.missingVoice;
  TtsLanguageMode get languageMode => _languageMode;
  String get selectedLanguageLabel => switch (_languageMode) {
    TtsLanguageMode.indonesian => 'Indonesia',
    TtsLanguageMode.english => 'English',
    TtsLanguageMode.auto => 'Auto',
  };
  double get speed => _speed;
  String get activeText => _currentFramedText;
  FormattedTextResult? get formattedResult => _currentFramedFormattedResult;
  bool get hasTextInFrame => _hasTextInFrame;
  Uint8List? get displayImageBytes => _displayImageBytes;
  OcrResult? get displayOcrResult => _displayOcrResult;
  String get noTextTitle => _noTextTitle;
  String get noTextMessage => _noTextMessage;
  String get missingVoiceCode => _missingVoiceCode;
  String get missingVoiceFallback => _missingVoiceFallback;

  SpeechBackAction get backAction => resolveSpeechBackAction(
    isTextView: isTextView,
    hasImage: canShowImageMode,
  );

  void _setupInitialAudio(String uiLangCode) {
    player.activeLanguageCodeNotifier.value = uiLangCode;
    ttsService.setUiLanguage(uiLangCode);
    ttsService.setLanguageMode(TtsLanguageMode.auto);
    ttsService.resetDocumentLanguageContext(resetMissingNotifications: true);

    player.onMissingVoicePack = (missing, fallback) {
      if (_disposed) return;
      _missingVoiceCode = missing;
      _missingVoiceFallback = fallback;
      if (_alertStatus != SpeechAlertStatus.noText) {
        _alertStatus = SpeechAlertStatus.missingVoice;
      }
      _notify();
    };
    player.onError = (_) => onAudioError?.call();
  }

  Future<void> initializePostFrame({
    required String uiLanguageCode,
    required bool autoPlayEnabled,
  }) async {
    await _loadPersistedLanguageMode();
    await _loadPersistedSpeed();
    if (_disposed) return;
    await ttsService.refreshVoiceAvailability(resetNotifications: true);
    if (_disposed) return;
    await player.setSpeed(_speed);
    if (_disposed) return;

    if (_hasTextInFrame) {
      await player.loadDocument(
        text: activeText,
        formattedResult: _currentFramedFormattedResult,
        languageMode: _languageMode,
        uiLanguageCode: uiLanguageCode,
        autoPlay: autoPlayEnabled,
        prewarm: true,
      );
    }
  }

  void onFrameChanging() {
    player.cancelAndReset().ignore();
    ttsService.resetDocumentLanguageContext();
  }

  void onSelectionComputed(
    LensSelectionResult result,
    FrameChangeTrigger trigger, {
    required AppStrings strings,
    required bool autoPlayEnabled,
    required String uiLanguageCode,
  }) {
    if (_disposed) return;
    final alertTitle = result.validation.getAlertTitle(strings);
    final alertMessage = result.validation.getAlertInstruction(strings);
    final decision = AutoPlayHelper.shouldAutoPlay(
      trigger: trigger,
      autoPlayEnabled: autoPlayEnabled,
      selectionResult: result,
    );

    final sameActiveText =
        trigger == FrameChangeTrigger.initialLoad &&
        result.hasText &&
        _currentFramedText.trim().isNotEmpty &&
        result.text.trim() == _currentFramedText.trim() &&
        (player.isPlayingNotifier.value || player.isPreparingNotifier.value);

    _hasTextInFrame = result.hasText;
    if (result.hasText) {
      _currentFramedText = result.text;
      _currentFramedFormattedResult = result.formattedResult;
      if (showNoTextAlert) _alertStatus = SpeechAlertStatus.none;
    } else {
      _currentFramedText = '';
      _currentFramedFormattedResult = null;
      _noTextTitle = alertTitle;
      _noTextMessage = alertMessage;
    }
    _notify();

    if (decision == AutoPlayDecision.alertNoText) {
      player.cancelAndReset().ignore();
      triggerNoTextAlert(
        title: alertTitle,
        message: alertMessage,
        uiLanguageCode: uiLanguageCode,
      );
      return;
    }
    if (!result.hasText) {
      player.cancelAndReset().ignore();
      return;
    }
    if (!sameActiveText) {
      player
          .loadDocument(
            text: activeText,
            formattedResult: _currentFramedFormattedResult,
            languageMode: _languageMode,
            uiLanguageCode: uiLanguageCode,
            autoPlay: decision == AutoPlayDecision.speak,
            prewarm: true,
          )
          .ignore();
    }
  }

  void triggerNoTextAlert({
    required String title,
    required String message,
    required String uiLanguageCode,
  }) {
    _noTextTimer?.cancel();
    player.pauseForAlert().ignore();
    _noTextTitle = title;
    _noTextMessage = message;
    _alertStatus = SpeechAlertStatus.noText;
    _notify();

    final spoken = '$title. $message';
    HapticFeedback.mediumImpact();
    onAnnounce?.call(spoken);
    ttsService.setUiLanguage(uiLanguageCode);
    ttsService.speakAlert(spoken, languageCode: uiLanguageCode);

    _noTextTimer = Timer(const Duration(seconds: 3), dismissNoTextAlert);
  }

  void dismissNoTextAlert() {
    _noTextTimer?.cancel();
    if (!showNoTextAlert) return;
    _alertStatus = SpeechAlertStatus.none;
    _notify();
  }

  void dismissMissingVoiceBanner() {
    if (!showMissingVoiceBanner) return;
    _alertStatus = SpeechAlertStatus.none;
    _notify();
  }

  void showEmptyTextAlert(AppStrings strings, String uiLanguageCode) {
    triggerNoTextAlert(
      title: _noTextTitle.isNotEmpty ? _noTextTitle : strings.noTextFoundTitle,
      message: _noTextMessage.isNotEmpty
          ? _noTextMessage
          : strings.noTextFoundInstruction,
      uiLanguageCode: uiLanguageCode,
    );
  }

  void togglePlayPause(AppStrings strings, String uiLanguageCode) {
    if (!_hasTextInFrame || activeText.trim().isEmpty) {
      showEmptyTextAlert(strings, uiLanguageCode);
      return;
    }
    player.togglePlayPause().ignore();
  }

  bool toggleViewMode(AppStrings strings, String uiLanguageCode) {
    if (!isTextView) {
      if (!_hasTextInFrame || activeText.trim().isEmpty) {
        showEmptyTextAlert(strings, uiLanguageCode);
        return false;
      }
      _viewMode = SpeechViewMode.text;
      _notify();
      return false;
    }
    _viewMode = SpeechViewMode.image;
    _notify();
    return true;
  }

  void switchToImageView() {
    _viewMode = SpeechViewMode.image;
    _notify();
  }

  /// Kembalikan ke mode teks tanpa mengubah kondisi lain.
  ///
  /// Dipakai setelah sheet tampilan ditutup: mode yang aktif sebelum sheet
  /// dibuka harus tetap sama, ketukan di area kosong luar sheet hanya
  /// menutup sheet, bukan memindah halaman.
  void switchToTextView() {
    if (isTextView) return;
    _viewMode = SpeechViewMode.text;
    _notify();
  }

  void cycleSpeed() {
    _speed = switch (_speed) {
      1.0 => 1.25,
      1.25 => 1.5,
      1.5 => 2.0,
      _ => 1.0,
    };
    _notify();
    player.setSpeed(_speed).ignore();
    _persistSpeed().ignore();
  }

  Future<void> _loadPersistedSpeed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_speechSpeedKey);
      if (saved != null && const [1.0, 1.25, 1.5, 2.0].contains(saved)) {
        _speed = saved;
        _notify();
      }
    } catch (_) {
      // Tanpa penyimpanan, pakai kecepatan normal.
    }
  }

  Future<void> _persistSpeed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_speechSpeedKey, _speed);
  }

  Future<void> selectLanguage(
    String label, {
    required String uiLanguageCode,
  }) async {
    final wasPlaying = player.isPlayingNotifier.value;
    final currentChar = player.currentCharIndexNotifier.value;
    _languageMode = _parseLanguageMode(label);
    if (showMissingVoiceBanner) _alertStatus = SpeechAlertStatus.none;
    _notify();

    await _savePersistedLanguageMode(label);
    if (_disposed) return;

    ttsService.setLanguageMode(_languageMode);
    ttsService.resetDocumentLanguageContext(resetMissingNotifications: true);
    _checkExplicitLanguageAvailability();

    if (_hasTextInFrame && activeText.trim().isNotEmpty) {
      await player.loadDocument(
        text: activeText,
        formattedResult: _currentFramedFormattedResult,
        languageMode: _languageMode,
        uiLanguageCode: uiLanguageCode,
        autoPlay: wasPlaying,
        prewarm: true,
        initialCharIndex: currentChar,
      );
    }
  }

  Future<void> refreshVoicesOnResume() async {
    await ttsService.refreshVoiceAvailability(resetNotifications: true);
    if (_disposed || !showMissingVoiceBanner) return;
    if (!ttsService.isLanguageVoiceAvailable(_missingVoiceCode)) return;
    await player.refreshVoicesAndInvalidateCache();
    if (_disposed) return;
    _alertStatus = SpeechAlertStatus.none;
    _notify();
  }

  void _checkExplicitLanguageAvailability() {
    if (_languageMode == TtsLanguageMode.auto) return;
    final langCode = _languageMode == TtsLanguageMode.english
        ? TextLanguageDetector.englishCode
        : TextLanguageDetector.indonesianCode;
    if (ttsService.isLanguageVoiceAvailable(langCode)) return;

    _missingVoiceCode = langCode;
    _missingVoiceFallback = langCode == TextLanguageDetector.englishCode
        ? TextLanguageDetector.indonesianCode
        : TextLanguageDetector.englishCode;
    _alertStatus = SpeechAlertStatus.missingVoice;
    _notify();
  }

  Future<void> _prepareOrientedPreview(
    Uint8List? bytes,
    OcrResult? result,
  ) async {
    final degrees = result?.appliedOrientationRotation ?? 0;
    if (bytes == null || result == null || degrees == 0) return;

    try {
      final rotatedBytes = await OcrPreprocessor.rotate(bytes, degrees);
      if (_disposed) return;
      final rotatedResult = OrientationTransform.rotateResultForDisplay(
        result,
        degrees,
      );
      _displayImageBytes = rotatedBytes;
      _displayOcrResult = rotatedResult;
      lensSelectionController.resetToFullImage(rotatedResult.imageSize);
      _notify();
    } catch (error) {
      debugPrint('[SpeechController] Preview rotation failed: $error');
    }
  }

  TtsLanguageMode _parseLanguageMode(String value) => switch (value) {
    'Indonesia' => TtsLanguageMode.indonesian,
    'English' => TtsLanguageMode.english,
    _ => TtsLanguageMode.auto,
  };

  Future<void> _loadPersistedLanguageMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_speechLanguageModeKey);
      if (saved == 'Auto' || saved == 'Indonesia' || saved == 'English') {
        _languageMode = _parseLanguageMode(saved!);
        ttsService.setLanguageMode(_languageMode);
        _notify();
        return;
      }
      ttsService.setLanguageMode(TtsLanguageMode.auto);
    } catch (_) {
      ttsService.setLanguageMode(TtsLanguageMode.auto);
    }
  }

  Future<void> _savePersistedLanguageMode(String mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_speechLanguageModeKey, mode);
    } catch (_) {}
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _noTextTimer?.cancel();
    player.onMissingVoicePack = null;
    player.onError = null;
    if (_ownsPlayer) player.dispose().ignore();
    ttsService.stop();
    fontSizeNotifier.dispose();
    lensSelectionController.dispose();
    super.dispose();
  }
}
