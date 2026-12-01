import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/ocr/orientation/orientation_transform.dart';
import 'package:eye_lens/features/ocr/preprocessing/ocr_preprocessor.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';
import 'package:eye_lens/core/services/language_provider.dart';
import 'package:eye_lens/features/settings/logic/settings_provider.dart';
import 'package:eye_lens/core/services/display_preferences_provider.dart';
import 'package:eye_lens/features/speech/logic/auto_play_helper.dart';
import 'package:eye_lens/features/image_area/logic/lens_selection_controller.dart';
import 'package:eye_lens/features/image_area/logic/lens_selection_helper.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';
import 'package:eye_lens/features/speech/logic/playback_clock.dart';
import 'package:eye_lens/features/speech/logic/playback_progress_estimator.dart';
import 'package:eye_lens/features/speech/logic/speech_back_navigation.dart';
import 'package:eye_lens/features/speech/logic/tts_timeline_mapper.dart';
import 'package:eye_lens/core/widgets/feedback_dialog.dart';
import 'package:eye_lens/features/camera/screen/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/features/settings/screen/faq_screen.dart';
import 'package:eye_lens/features/settings/screen/settings_screen.dart';
import 'package:eye_lens/features/appearance/screen/appearance_sheet.dart';
import 'package:eye_lens/features/speech/screen/widgets/audio_player_bar.dart';
import 'package:eye_lens/features/settings/screen/widgets/language_sheet.dart';
import 'package:eye_lens/features/speech/screen/widgets/speech_body_view.dart';
import 'package:eye_lens/features/speech/screen/widgets/speech_mode_toggle_button.dart';
import 'package:eye_lens/features/speech/screen/widgets/speech_top_action_bar.dart';

class SpeechScreen extends StatefulWidget {
  final String text;
  final bool hasImage;
  final Uint8List? imageBytes;
  final OcrResult? ocrResult;

  const SpeechScreen({
    super.key,
    this.text = 'yesterday\ntoday\ntomorrow',
    this.hasImage = false,
    this.imageBytes,
    this.ocrResult,
  });

  @override
  State<SpeechScreen> createState() => _SpeechScreenState();
}

class _SpeechScreenState extends State<SpeechScreen> {
  late bool _isTextView;
  final ValueNotifier<double> _fontSizeNotifier = ValueNotifier<double>(32.0);
  final ValueNotifier<bool> _isPlayingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _currentCharIndexNotifier = ValueNotifier<int>(0);
  final ValueNotifier<Duration> _positionNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  late TtsTimelineMapper _timeline;
  final PlaybackClock _clock = PlaybackClock();
  final ValueNotifier<Duration> _totalDurationNotifier =
      ValueNotifier<Duration>(Duration.zero);

  /// Karakter per detik hasil pengukuran nyata, per nilai kecepatan. Setelah
  /// satu bacaan penuh, durasi total memakai angka nyata ini alih-alih tebakan.
  final Map<double, double> _measuredCharsPerSecond = {};

  /// Perkiraan total durasi dari laju bicara yang sedang berjalan.
  ///
  /// `flutter_tts` tidak memberi durasi audio, jadi angka ini diproyeksikan
  /// dari rasio "detik nyata per karakter" lalu dihaluskan. Diperbarui terus
  /// selama pemutaran, bukan menunggu bacaan selesai.
  PlaybackProgressEstimator? _estimator;
  bool _playbackStartedFromBeginning = false;
  bool _isSeeking = false;
  bool _hasPlayedToEnd = false;
  Timer? _positionTicker;
  String _selectedLanguage = 'Indonesia'; // 'Indonesia' or 'English'
  double _speed = 1.0;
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

  void _rebuildTimeline() {
    _timeline = TtsTimelineMapper(
      text: _activeText,
      speedMultiplier: _speed,
      charsPerSecond:
          _measuredCharsPerSecond[_speed] ??
          TtsTimelineMapper.defaultCharsPerSecond,
    );
    _totalDurationNotifier.value = _timeline.totalDuration;
    _resetEstimator();
  }

  void _startPositionTicker() {
    _positionTicker?.cancel();
    _positionTicker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || !_isPlayingNotifier.value || _isSeeking) return;
      final current = _clock.tick();
      final total = _resolveTotalDuration();
      if (total.inMilliseconds <= 0) return;
      _positionNotifier.value = _estimator?.clampPosition(current) ?? current;
      _progressNotifier.value =
          _estimator?.progressFor(current, isPlaying: true) ??
          (current.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    });
  }

  /// Total durasi yang ditampilkan.
  ///
  /// Estimator menaksir total dari laju bicara nyata dan tidak pernah
  /// menyusut, sehingga label durasi berhenti di angka yang wajar dan bar
  /// tidak mentok di 100% sambil menunggu audio selesai.
  Duration _resolveTotalDuration() {
    final estimated = _estimator?.total;
    if (estimated != null && estimated.inMilliseconds > 0) {
      if (_totalDurationNotifier.value != estimated) {
        _totalDurationNotifier.value = estimated;
      }
      return estimated;
    }
    return _timeline.totalDuration;
  }

  /// Bangun estimator baru dari timeline terbaru.
  void _resetEstimator() {
    _estimator = PlaybackProgressEstimator(
      textLength: _activeText.replaceAll(RegExp(r'\s'), '').length,
      initialTotal: _timeline.totalDuration,
    );
  }

  void _stopPositionTicker() {
    _positionTicker?.cancel();
    _positionTicker = null;
  }

  /// Simpan kecepatan baca nyata setelah satu bacaan penuh selesai.
  ///
  /// `flutter_tts` tidak memberi durasi audio, jadi angka ini diambil dari
  /// detik asli yang benar-benar terpakai. Bacaan berikutnya memakainya untuk
  /// timeline yang mendekati audio asli, bukan tebakan 14 karakter/detik.
  void _recalibrateCharsPerSecond(Duration elapsed) {
    if (!_playbackStartedFromBeginning) return;
    final chars = _activeText.replaceAll(RegExp(r'\s'), '').length;
    if (chars < 20) return;
    final seconds = elapsed.inMilliseconds / 1000.0;
    if (seconds < 1.0) return;

    final cps = chars / seconds;
    if (!cps.isFinite) return;

    _measuredCharsPerSecond[_speed] = cps.clamp(2.0, 60.0);
    _timeline = TtsTimelineMapper(
      text: _activeText,
      speedMultiplier: _speed,
      charsPerSecond: _measuredCharsPerSecond[_speed]!,
    );
    _estimator?.calibrateTotal(_timeline.totalDuration);
  }

  void _onFrameChanging() {
    _stopPositionTicker();
    _ttsService.stop();
    _isPlayingNotifier.value = false;
    _clock.reset();
    _hasPlayedToEnd = false;
    _resetEstimator();
    _progressNotifier.value = 0.0;
    _currentCharIndexNotifier.value = 0;
    _positionNotifier.value = Duration.zero;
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
      _rebuildTimeline();
    });
    _clock.reset();
    _hasPlayedToEnd = false;
    _resetEstimator();
    _positionNotifier.value = Duration.zero;
    _progressNotifier.value = 0.0;
    _currentCharIndexNotifier.value = 0;

    if (decision == AutoPlayDecision.alertNoText) {
      _triggerNoTextAlert(title: alertTitle, message: alertMessage);
    } else if (decision == AutoPlayDecision.speak) {
      _startSpeech();
    }
  }

  void _triggerNoTextAlert({required String title, required String message}) {
    _dismissNoTextAlert();
    _stopPositionTicker();
    _isPlayingNotifier.value = false;
    // Jam berhenti tanpa mereset posisi: seek bar dokumen tetap di tempatnya
    // selama suara peringatan diputar.
    _clock.pause();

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

    final langCode = _selectedLanguage == 'Indonesia' ? 'id-ID' : 'en-US';
    _ttsService.setLanguage(langCode);
    _ttsService.speakAlert(fullSpokenText);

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

  Future<void> _startSpeech({int? startCharIndex}) async {
    if (!_hasTextInFrame || _activeText.trim().isEmpty) {
      final strings = AppStrings.of(context);
      final title = _noTextAlertTitle.isNotEmpty
          ? _noTextAlertTitle
          : strings.noTextFoundTitle;
      final msg = _noTextAlertMessage.isNotEmpty
          ? _noTextAlertMessage
          : strings.noTextFoundInstruction;
      _triggerNoTextAlert(title: title, message: msg);
      return;
    }

    final hasFinished =
        _hasPlayedToEnd ||
        _currentCharIndexNotifier.value >= _activeText.length;
    final targetIndex =
        startCharIndex ?? (hasFinished ? 0 : _currentCharIndexNotifier.value);

    if (hasFinished && startCharIndex == null) {
      // Putar ulang dari awal setelah bacaan selesai, bukan dari ujung teks.
      _hasPlayedToEnd = false;
      _currentCharIndexNotifier.value = 0;
      _positionNotifier.value = Duration.zero;
      _progressNotifier.value = 0.0;
      _clock.seek(Duration.zero);
    }

    // Kalibrasi durasi hanya boleh dari bacaan utuh yang dimulai dari awal dan
    // tidak pernah di-seek, karena posisi jam harus mencerminkan seluruh teks.
    _playbackStartedFromBeginning = startCharIndex == null && targetIndex == 0;

    _ttsService.setSpeed(_speed).ignore();

    if (_currentFramedFormattedResult != null) {
      await _ttsService.speakFormattedResult(
        _currentFramedFormattedResult!,
        startCharIndex: targetIndex,
      );
    } else {
      await _ttsService.speak(_activeText, startCharIndex: targetIndex);
    }
  }

  void _handleSeekStart(double value) {
    _isSeeking = true;
    _clock.pause();
  }

  void _handleSeekChanged(double value) {
    final clamped = value.clamp(0.0, 1.0);
    final previewDuration = _timeline.durationForProgress(clamped);
    _progressNotifier.value = clamped;
    _positionNotifier.value = previewDuration;
  }

  Future<void> _handleSeekEnd(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    final targetDuration = _timeline.durationForProgress(clamped);
    final targetCharIndex = _timeline.charIndexForDuration(targetDuration);

    _isSeeking = false;
    _hasPlayedToEnd = false;
    _playbackStartedFromBeginning = false;
    _positionNotifier.value = targetDuration;
    _progressNotifier.value = clamped;
    _currentCharIndexNotifier.value = targetCharIndex;
    _clock.seek(targetDuration);

    if (_isPlayingNotifier.value) {
      _clock.start();
      await _startSpeech(startCharIndex: targetCharIndex);
    } else {
      await _ttsService.seekToCharIndex(targetCharIndex);
    }
  }

  Future<void> _seekRelativeSeconds(int deltaSeconds) async {
    if (_timeline.isEmpty) return;
    final totalMs = _timeline.totalDuration.inMilliseconds;
    final targetMs =
        (_positionNotifier.value.inMilliseconds + deltaSeconds * 1000).clamp(
          0,
          totalMs,
        );
    final targetDuration = Duration(milliseconds: targetMs);
    final targetProgress = _timeline.progressForDuration(targetDuration);
    await _handleSeekEnd(targetProgress);
  }

  @override
  void initState() {
    super.initState();
    _lensSelectionController = LensSelectionController();
    _fontSizeNotifier.value = Provider.of<DisplayPreferencesProvider>(
      context,
      listen: false,
    ).fontSize;
    _isTextView = widget.imageBytes == null && !widget.hasImage;

    _currentFramedText = widget.text;
    _currentFramedFormattedResult = widget.ocrResult?.formattedResult;
    _hasTextInFrame = widget.text.trim().isNotEmpty;
    _rebuildTimeline();
    _displayImageBytes = widget.imageBytes;
    _displayOcrResult = widget.ocrResult;
    _prepareOrientedPreview();

    final langProv = Provider.of<LanguageProvider>(context, listen: false);
    _selectedLanguage = langProv.isEnglish ? 'English' : 'Indonesia';

    _ttsService.onProgress = (double progress, String word, [int? charIndex]) {
      if (!mounted || _isSeeking) return;
      // Posisi dasar digerakkan jam nyata. Callback kata hanya menyorot teks,
      // memperbarui taksiran total durasi, dan memberi acuan ke jam.
      if (charIndex != null) {
        _currentCharIndexNotifier.value = charIndex;
        _estimator?.observe(elapsed: _clock.position, charIndex: charIndex);
        _clock.anchorTo(_timeline.durationForCharIndex(charIndex));
      } else if (progress >= 1.0) {
        _hasPlayedToEnd = true;
        _clock.seek(_timeline.totalDuration);
      }
    };

    _ttsService.onStart = () {
      if (!mounted) return;
      _isPlayingNotifier.value = true;
      // Handler start terpicu di setiap potongan/paragraf; jam hanya
      // dilanjutkan bila memang sedang berhenti.
      _clock.start();
      _startPositionTicker();
    };

    _ttsService.onPause = () {
      if (!mounted) return;
      _isPlayingNotifier.value = false;
      _clock.pause();
      _stopPositionTicker();
    };

    _ttsService.onCompletion = () {
      if (!mounted) return;
      _isPlayingNotifier.value = false;
      _stopPositionTicker();
      // Detik asli yang terpakai menjadi acuan kalibrasi durasi ke depan.
      final elapsed = _clock.position;
      _clock.pause();
      _recalibrateCharsPerSecond(elapsed);
      // Berhenti di ujung: bar tetap di 100% dan posisi akhir. Total yang sudah
      // memanjang selama pemutaran dipertahankan agar label detik tidak
      // menyusut tiba-tiba.
      _hasPlayedToEnd = true;
      final displayed = _totalDurationNotifier.value;
      final timelineEnd = _timeline.totalDuration;
      final end = displayed > timelineEnd ? displayed : timelineEnd;
      _totalDurationNotifier.value = end;
      _clock.seek(end);
      _positionNotifier.value = end;
      _progressNotifier.value = _timeline.isEmpty ? 0.0 : 1.0;
      _currentCharIndexNotifier.value = _activeText.length;
      _playbackStartedFromBeginning = false;
    };
    _ttsService.onError = (_) {
      if (!mounted) return;
      _isPlayingNotifier.value = false;
      _clock.pause();
      _stopPositionTicker();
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
      final langCode = _selectedLanguage == 'Indonesia' ? 'id-ID' : 'en-US';
      await _ttsService.setLanguage(langCode);
      await _ttsService.setSpeed(_speed);
      if (mounted && _hasTextInFrame && _isTextView) {
        await _startSpeech();
      }
    });
  }

  Future<void> _prepareOrientedPreview() async {
    final bytes = widget.imageBytes;
    final result = widget.ocrResult;
    final degrees = result?.appliedOrientationRotation ?? 0;
    if (bytes == null || result == null || degrees == 0) return;

    try {
      final rotatedBytes = await OcrPreprocessor.rotate(bytes, degrees);
      if (!mounted) return;
      setState(() {
        _displayImageBytes = rotatedBytes;
        _displayOcrResult = OrientationTransform.rotateResultForDisplay(
          result,
          degrees,
        );
      });
    } catch (error) {
      debugPrint('[SpeechScreen] Preview rotation failed: $error');
    }
  }

  @override
  void dispose() {
    _stopPositionTicker();
    _noTextAlertDismissTimer?.cancel();
    _ttsService.stop();
    _ttsService.onProgress = null;
    _ttsService.onStart = null;
    _ttsService.onPause = null;
    _ttsService.onCompletion = null;
    _ttsService.onError = null;
    _positionNotifier.dispose();
    _currentCharIndexNotifier.dispose();
    _progressNotifier.dispose();
    _isPlayingNotifier.dispose();
    _totalDurationNotifier.dispose();
    _fontSizeNotifier.dispose();
    _lensSelectionController.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (_isPlayingNotifier.value) {
      _ttsService.pause();
    } else {
      _startSpeech();
    }
  }

  void _onToggleTextView() {
    if (!_isTextView) {
      // Ingin beralih dari gambar ke teks
      if (!_hasTextInFrame || _activeText.trim().isEmpty) {
        final strings = AppStrings.of(context);
        final title = _noTextAlertTitle.isNotEmpty
            ? _noTextAlertTitle
            : strings.noTextFoundTitle;
        final msg = _noTextAlertMessage.isNotEmpty
            ? _noTextAlertMessage
            : strings.noTextFoundInstruction;
        _triggerNoTextAlert(title: title, message: msg);
        return;
      }
      setState(() {
        _isTextView = true;
      });
    } else {
      // Kembali dari teks ke gambar: tutup sheet appearance jika terbuka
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
      _rebuildTimeline();
    });
    final synced = _timeline.durationForCharIndex(
      _currentCharIndexNotifier.value,
    );
    _positionNotifier.value = synced;
    _progressNotifier.value = _timeline.progressForDuration(synced);
    // Timeline baru punya total durasi berbeda; pindahkan jam ke posisi teks
    // yang sama agar bar tidak melompat saat kecepatan diganti.
    _clock.seek(synced);
    _ttsService.setSpeed(_speed);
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
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final hasValidImage = widget.imageBytes != null || widget.hasImage;

    // Back sistem (gesture/tombol) mengikuti perilaku tombol back di layar:
    // dari mode teks kembali ke gambar dulu, selain itu menutup layar.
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
                progressNotifier: _progressNotifier,
                currentCharIndexNotifier: _currentCharIndexNotifier,
                onProgressChanged: (val) {
                  _progressNotifier.value = val;
                  _ttsService.seekTo(val);
                },
                onCharIndexChanged: (idx) {
                  _currentCharIndexNotifier.value = idx;
                  _ttsService.seekToCharIndex(idx);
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
              child: ValueListenableBuilder<double>(
                valueListenable: _progressNotifier,
                builder: (context, progress, _) {
                  return ValueListenableBuilder<Duration>(
                    valueListenable: _positionNotifier,
                    builder: (context, currentPosition, _) {
                      return ValueListenableBuilder<bool>(
                        valueListenable: _isPlayingNotifier,
                        builder: (context, isPlaying, _) {
                          return ValueListenableBuilder<Duration>(
                            valueListenable: _totalDurationNotifier,
                            builder: (context, totalDuration, _) {
                              return AudioPlayerBar(
                                isTextView: _isTextView,
                                isDark: isDark,
                                cursorColorEnabled: themeProvider.cursorColor,
                                highlightColor: themeProvider.highlightColor,
                                progress: progress,
                                currentPosition: currentPosition,
                                totalDuration: totalDuration,
                                onSeekStart: _handleSeekStart,
                                onSeekChanged: _handleSeekChanged,
                                onSeekEnd: _handleSeekEnd,
                                selectedLanguage: _selectedLanguage,
                                onLanguageTap: () {
                                  LanguageBottomSheet.show(
                                    context,
                                    strings: strings,
                                    isDark: isDark,
                                    selectedLanguage: _selectedLanguage,
                                    onLanguageSelected: (lang) async {
                                      setState(() {
                                        _selectedLanguage = lang;
                                      });
                                      final langCode = lang == 'Indonesia'
                                          ? 'id-ID'
                                          : 'en-US';
                                      await _ttsService.setLanguage(langCode);
                                      if (_isPlayingNotifier.value) {
                                        await _startSpeech();
                                      }
                                    },
                                  );
                                },
                                onRewind: () {
                                  _seekRelativeSeconds(-10);
                                },
                                isPlaying: isPlaying,
                                onPlayPause: _togglePlayPause,
                                onForward: () {
                                  _seekRelativeSeconds(10);
                                },
                                speed: _speed,
                                onSpeedTap: _onSpeedTap,
                                bottomPadding: bottomPadding,
                              );
                            },
                          );
                        },
                      );
                    },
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
