import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/speech/audio_player_adapter.dart';
import 'package:eye_lens/services/speech/audio_word_timeline.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/services/speech/tts_audio_cache.dart';
import 'package:eye_lens/services/speech/tts_audio_synthesizer.dart';
import 'package:eye_lens/services/speech/tts_segment_planner.dart';
import 'package:eye_lens/services/speech/tts_service.dart';

export 'package:eye_lens/services/speech/audio_player_adapter.dart';

part 'document_audio_playback_part.dart';
part 'document_audio_synthesizer_queue.dart';

/// Status siklus hidup pemutaran audio dokumen pada [DocumentAudioPlayer].
enum AudioPlaybackStatus {
  idle,
  preparing,
  playing,
  paused,
  completed,
  fallbackStreaming,
  error,
}

/// Pengendali tunggal (*Single Source of Truth*) pemutaran audio dokumen EyeLens.
///
/// Alur Baca Suara (TTS):
/// 1. [SpeechScreen] / [SpeechController] memanggil [DocumentAudioPlayer].
/// 2. [TtsSegmentPlanner] memecah teks menjadi segmen kalimat/klausa pendek.
/// 3. [TtsAudioSynthesizer] mensintesis segmen ke berkas WAV offline (cache LRU via [TtsAudioCache]).
/// 4. [AudioPlayerAdapter] memutar WAV dan [AudioWordTimeline] menyinkronkan highlight kata.
/// 5. Jika synthesizer native tidak tersedia, fallback aman ke streaming [TtsService].
class DocumentAudioPlayer {
  final TtsAudioSynthesizer _synthesizer;
  final AudioPlayerAdapter _audioAdapter;
  final TtsAudioCache _cache;
  final TtsService _fallbackTts;

  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isPreparingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double?> prepareProgressNotifier = ValueNotifier<double?>(
    null,
  );
  final ValueNotifier<Duration> positionNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  final ValueNotifier<Duration> totalDurationNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<int> currentCharIndexNotifier = ValueNotifier<int>(0);
  final ValueNotifier<String> activeLanguageCodeNotifier =
      ValueNotifier<String>(TextLanguageDetector.indonesianCode);

  void Function(String missingCode, String fallbackCode)? onMissingVoicePack;
  void Function(String message)? onError;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<AudioPlayerPlaybackState>? _stateSub;

  String _text = '';
  FormattedTextResult? _formattedResult;
  TtsLanguageMode _languageMode = TtsLanguageMode.auto;
  String _uiLanguageCode = TextLanguageDetector.indonesianCode;
  double _speed = 1.0;

  AudioWordTimeline? _timeline;
  AudioPlaybackStatus _status = AudioPlaybackStatus.idle;
  int _sessionId = 0;
  int _voiceGeneration = 0;
  bool _isPreparedForCurrentDoc = false;
  bool _usingFallbackStreaming = false;
  bool _hasPlayedToEnd = false;
  bool _isDragging = false;
  bool _isCommittingSeek = false;
  bool _playWhenPrepared = false;
  bool _disposed = false;
  Duration? _pendingStartPosition;
  int? _pendingStartCharIndex;

  DocumentAudioPlayer({
    TtsAudioSynthesizer? synthesizer,
    AudioPlayerAdapter? audioAdapter,
    TtsAudioCache? cache,
    TtsService? fallbackTts,
  }) : _synthesizer = synthesizer ?? MethodChannelTtsAudioSynthesizer(),
       _audioAdapter = audioAdapter ?? JustAudioPlayerAdapter(),
       _cache = cache ?? TtsAudioCache(),
       _fallbackTts = fallbackTts ?? TtsService() {
    _positionSub = _audioAdapter.positionStream.listen(_onAudioPosition);
    _stateSub = _audioAdapter.playbackStateStream.listen(_onAudioState);
  }

  AudioPlaybackStatus get status => _status;
  double get speed => _speed;
  bool get isUsingFallbackStreaming => _usingFallbackStreaming;
  bool get hasPreparedAudio => _isPreparedForCurrentDoc && _timeline != null;
  AudioWordTimeline? get timeline => _timeline;

  /// Muat dokumen baru (mis. saat layar dibuka, bingkai crop selesai dihitung,
  /// atau mode bahasa diganti).
  Future<void> loadDocument({
    required String text,
    FormattedTextResult? formattedResult,
    required TtsLanguageMode languageMode,
    required String uiLanguageCode,
    bool autoPlay = false,
    bool prewarm = true,
    int? initialCharIndex,
  }) async {
    if (_disposed) return;

    final sessionId = ++_sessionId;
    await _cancelActiveOperations(sessionId: sessionId);
    if (_disposed || sessionId != _sessionId) return;

    _text = text;
    _formattedResult = formattedResult;
    _languageMode = languageMode;
    _uiLanguageCode = uiLanguageCode;
    _timeline = null;
    _status = AudioPlaybackStatus.idle;
    _isPreparedForCurrentDoc = false;
    _usingFallbackStreaming = false;
    _hasPlayedToEnd = false;
    _isDragging = false;
    _isCommittingSeek = false;
    _playWhenPrepared = autoPlay;
    _pendingStartPosition = null;
    _pendingStartCharIndex = initialCharIndex;

    isPlayingNotifier.value = false;
    isPreparingNotifier.value = false;
    prepareProgressNotifier.value = null;
    positionNotifier.value = Duration.zero;
    totalDurationNotifier.value = Duration.zero;
    progressNotifier.value = 0.0;
    currentCharIndexNotifier.value = (initialCharIndex ?? 0).clamp(
      0,
      text.length,
    );
    activeLanguageCodeNotifier.value = _initialLanguageForMode(
      languageMode,
      uiLanguageCode,
    );

    if (text.trim().isEmpty) return;

    if (autoPlay || (prewarm && _synthesizer.isSupported)) {
      await _prepareAudio(
        sessionId: sessionId,
        autoPlay: autoPlay,
        startCharIndex: initialCharIndex,
      );
    }
  }

  /// Hentikan pemutaran dan sintesis saat pengguna mulai menggeser bingkai crop.
  Future<void> cancelAndReset() async {
    if (_disposed) return;
    final sessionId = ++_sessionId;
    _playWhenPrepared = false;
    await _cancelActiveOperations(sessionId: sessionId);
    if (_disposed || sessionId != _sessionId) return;

    _status = AudioPlaybackStatus.idle;
    _isPreparedForCurrentDoc = false;
    _timeline = null;
    _hasPlayedToEnd = false;
    _isDragging = false;
    _isCommittingSeek = false;
    isPlayingNotifier.value = false;
    isPreparingNotifier.value = false;
    prepareProgressNotifier.value = null;
    positionNotifier.value = Duration.zero;
    totalDurationNotifier.value = Duration.zero;
    progressNotifier.value = 0.0;
    currentCharIndexNotifier.value = 0;
  }

  /// Jeda audio dokumen tanpa mereset posisi (mis. saat suara alert diputar).
  Future<void> pauseForAlert() async {
    if (_disposed) return;
    _playWhenPrepared = false;
    if (_usingFallbackStreaming) {
      _status = AudioPlaybackStatus.paused;
      isPlayingNotifier.value = false;
      return;
    }
    if (isPlayingNotifier.value) {
      await _audioAdapter.pause();
      if (_disposed) return;
      _status = AudioPlaybackStatus.paused;
      isPlayingNotifier.value = false;
    }
  }

  /// Mulai atau lanjutkan pemutaran.
  Future<void> play() => _playImpl();

  /// Jeda pemutaran tepat di milidetik saat ini.
  Future<void> pause() => _pauseImpl();

  Future<void> togglePlayPause() async {
    if (isPlayingNotifier.value) {
      await pause();
    } else if (isPreparingNotifier.value && _playWhenPrepared) {
      _playWhenPrepared = false;
    } else {
      await play();
    }
  }

  /// Dipanggil saat pengguna mulai menggeser thumb seek bar.
  void beginSeek() {
    _isDragging = true;
  }

  /// Pratinjau posisi dan kata secara mulus selama jari menggeser seek bar.
  void updateSeekPreview(double progress) => _updateSeekPreviewImpl(progress);

  /// Terapkan posisi akhir saat jari dilepas dari seek bar (tanpa flicker).
  Future<void> commitSeek(double progress) => _commitSeekImpl(progress);

  /// Lompat tepat ke posisi [target] dalam detik/milidetik audio asli.
  Future<void> seekToPosition(Duration target) => _seekToPositionImpl(target);

  /// Lompat relatif sebesar [deltaSeconds] (mis. `-10` atau `+10` detik asli).
  Future<void> seekRelativeSeconds(int deltaSeconds) =>
      _seekRelativeSecondsImpl(deltaSeconds);

  /// Lompat ke kata pada [charIndex] (dipanggil saat user mengetuk kata di teks).
  Future<void> seekToCharIndex(int charIndex) => _seekToCharIndexImpl(charIndex);

  /// Ubah kecepatan pemutaran (`1.0`, `1.25`, `1.5`, `2.0`) secara real-time.
  Future<void> setSpeed(double newSpeed) async {
    if (_disposed) return;
    _speed = newSpeed;
    if (_isPreparedForCurrentDoc && !_usingFallbackStreaming) {
      await _audioAdapter.setSpeed(newSpeed);
    } else {
      await _fallbackTts.setSpeed(newSpeed);
    }
  }

  /// Dipanggil saat pengguna kembali dari pengaturan unduh suara Android.
  Future<void> refreshVoicesAndInvalidateCache() async {
    if (_disposed) return;
    _voiceGeneration++;
    await _synthesizer.refreshVoices();
    await _cache.clear();
  }

  Future<void> _cancelActiveOperations({required int sessionId}) async {
    await _synthesizer.cancel(sessionId: sessionId - 1);
    if (_usingFallbackStreaming) {
      await _fallbackTts.stop();
    } else {
      await _audioAdapter.stop();
    }
  }

  String _initialLanguageForMode(TtsLanguageMode mode, String uiLang) {
    return switch (mode) {
      TtsLanguageMode.indonesian => TextLanguageDetector.indonesianCode,
      TtsLanguageMode.english => TextLanguageDetector.englishCode,
      TtsLanguageMode.auto =>
        uiLang.toLowerCase().startsWith('en')
            ? TextLanguageDetector.englishCode
            : TextLanguageDetector.indonesianCode,
    };
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _sessionId++;
    await _synthesizer.cancel();
    await _positionSub?.cancel();
    await _stateSub?.cancel();
    await _audioAdapter.dispose();

    if (_usingFallbackStreaming) {
      _fallbackTts.onProgress = null;
      _fallbackTts.onStart = null;
      _fallbackTts.onPause = null;
      _fallbackTts.onCompletion = null;
      _fallbackTts.onError = null;
      _fallbackTts.onActiveLanguageChanged = null;
      _fallbackTts.onMissingVoicePack = null;
      await _fallbackTts.stop();
    }

    isPlayingNotifier.dispose();
    isPreparingNotifier.dispose();
    prepareProgressNotifier.dispose();
    positionNotifier.dispose();
    totalDurationNotifier.dispose();
    progressNotifier.dispose();
    currentCharIndexNotifier.dispose();
    activeLanguageCodeNotifier.dispose();
  }
}
