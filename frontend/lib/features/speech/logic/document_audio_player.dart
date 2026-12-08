import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';
import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_cache.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_synthesizer.dart';
import 'package:eye_lens/features/speech/logic/tts_segment_planner.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Status pemutaran ringkas dari mesin audio.
class AudioPlayerPlaybackState {
  final bool playing;
  final bool completed;

  const AudioPlayerPlaybackState({
    required this.playing,
    required this.completed,
  });
}

/// Adaptor pemutar audio agar `DocumentAudioPlayer` dapat diuji penuh secara
/// unit-test tanpa bergantung pada ExoPlayer native.
abstract class AudioPlayerAdapter {
  Stream<Duration> get positionStream;
  Stream<AudioPlayerPlaybackState> get playbackStateStream;

  Future<Duration?> setFilePath(String filePath, {Duration? initialPosition});
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> dispose();
}

/// Implementasi `AudioPlayerAdapter` berbasis `just_audio` (ExoPlayer/Media3)
/// dengan inisialisasi malas (lazy) agar aman di lingkungan test non-Android.
class JustAudioPlayerAdapter implements AudioPlayerAdapter {
  AudioPlayer? _player;
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<AudioPlayerPlaybackState> _stateController =
      StreamController<AudioPlayerPlaybackState>.broadcast();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _stateSub;
  bool _disposed = false;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;

    final created = AudioPlayer();
    _player = created;

    _positionSub = created
        .createPositionStream(
          steps: 1000,
          minPeriod: const Duration(milliseconds: 30),
          maxPeriod: const Duration(milliseconds: 50),
        )
        .listen((pos) {
          if (!_disposed) _positionController.add(pos);
        });

    _stateSub = created.playerStateStream.listen((state) {
      if (_disposed) return;
      final completed = state.processingState == ProcessingState.completed;
      _stateController.add(
        AudioPlayerPlaybackState(
          playing: state.playing && !completed,
          completed: completed,
        ),
      );
    });

    return created;
  }

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<AudioPlayerPlaybackState> get playbackStateStream =>
      _stateController.stream;

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
  }) async {
    if (_disposed) return null;
    final player = _ensurePlayer();
    return player.setFilePath(filePath, initialPosition: initialPosition);
  }

  @override
  Future<void> play() async {
    if (_disposed || _player == null) return;
    await _player!.play();
  }

  @override
  Future<void> pause() async {
    if (_disposed || _player == null) return;
    await _player!.pause();
  }

  @override
  Future<void> stop() async {
    if (_disposed || _player == null) return;
    await _player!.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed || _player == null) return;
    await _player!.seek(position);
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_disposed || _player == null) return;
    await _player!.setSpeed(speed);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _positionSub?.cancel();
    await _stateSub?.cancel();
    await _player?.dispose();
    _player = null;
    await _positionController.close();
    await _stateController.close();
  }
}

/// Pengendali tunggal (*Single Source of Truth*) pemutaran audio dokumen EyeLens.
///
/// Jalur utama (Android):
/// - Mensintesis teks per segmen kalimat/klausa ke satu berkas WAV offline
///   menggunakan `TtsAudioSynthesizer` (dengan cache disk LRU).
/// - Memutar berkas WAV melalui `just_audio` (ExoPlayer) sehingga durasi `MM:SS`,
///   posisi detik, seek, pause/resume, dan ganti kecepatan (`1x`–`2x`) 100% eksak
///   seperti Spotify — tanpa tebak-tebakan dan tidak pernah mundur.
/// - Menyinkronkan sorotan kata & indikator bahasa aktif melalui `AudioWordTimeline`.
///
/// Jalur cadangan (non-Android / test / kegagalan mesin TTS OEM):
/// - Jatuh ke streaming `TtsService.speak()` dengan progres karakter monoton.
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
      isPlayingNotifier.value = false;
      return;
    }
    if (isPlayingNotifier.value) {
      await _audioAdapter.pause();
      if (_disposed) return;
      isPlayingNotifier.value = false;
    }
  }

  /// Mulai atau lanjutkan pemutaran.
  Future<void> play() async {
    if (_disposed || _text.trim().isEmpty) return;

    if (isPreparingNotifier.value) {
      _playWhenPrepared = true;
      return;
    }

    if (_usingFallbackStreaming) {
      await _startFallbackStreaming(
        startCharIndex: _hasPlayedToEnd ? 0 : currentCharIndexNotifier.value,
      );
      return;
    }

    if (_isPreparedForCurrentDoc && _timeline != null) {
      if (_hasPlayedToEnd) {
        _hasPlayedToEnd = false;
        await _seekInternal(Duration.zero);
      }
      await _audioAdapter.setSpeed(_speed);
      if (_disposed) return;
      await _audioAdapter.play();
      if (_disposed) return;
      isPlayingNotifier.value = true;
      return;
    }

    _playWhenPrepared = true;
    await _prepareAudio(
      sessionId: _sessionId,
      autoPlay: true,
      startCharIndex: _hasPlayedToEnd ? 0 : currentCharIndexNotifier.value,
    );
  }

  /// Jeda pemutaran tepat di milidetik saat ini.
  Future<void> pause() async {
    if (_disposed) return;
    _playWhenPrepared = false;

    if (_usingFallbackStreaming) {
      await _fallbackTts.pause();
      if (_disposed) return;
      isPlayingNotifier.value = false;
      return;
    }

    await _audioAdapter.pause();
    if (_disposed) return;
    isPlayingNotifier.value = false;
  }

  Future<void> togglePlayPause() async {
    if (isPlayingNotifier.value) {
      await pause();
    } else if (isPreparingNotifier.value && _playWhenPrepared) {
      // Menekan tombol saat buffering membatalkan auto-play setelah siap.
      _playWhenPrepared = false;
    } else {
      await play();
    }
  }

  /// Dipanggil saat pengguna mulai menggeser thumb seek bar.
  void beginSeek() {
    _isDragging = true;
  }

  /// Pratinjau posisi dan kata secara mulus selama jari menggeser seek bar
  /// tanpa memanggil `player.seek()` berulang-ulang.
  void updateSeekPreview(double progress) {
    final clamped = progress.clamp(0.0, 1.0);
    final tl = _timeline;
    if (tl != null && !tl.isEmpty) {
      final previewPos = tl.positionForProgress(clamped);
      progressNotifier.value = clamped;
      positionNotifier.value = previewPos;
      currentCharIndexNotifier.value = tl.charIndexForPosition(previewPos);
      final lang = tl.languageCodeAtPosition(previewPos);
      if (lang != null && activeLanguageCodeNotifier.value != lang) {
        activeLanguageCodeNotifier.value = lang;
      }
      return;
    }

    // Mode fallback streaming
    progressNotifier.value = clamped;
    if (_text.isNotEmpty) {
      currentCharIndexNotifier.value = (clamped * _text.length)
          .round()
          .clamp(0, _text.length);
    }
  }

  /// Terapkan posisi akhir saat jari dilepas dari seek bar (tanpa flicker).
  Future<void> commitSeek(double progress) async {
    if (_disposed) return;
    final clamped = progress.clamp(0.0, 1.0);
    final tl = _timeline;

    if (tl != null && !tl.isEmpty && _isPreparedForCurrentDoc) {
      final target = tl.positionForProgress(clamped);
      await seekToPosition(target);
      return;
    }

    _isDragging = false;
    if (_usingFallbackStreaming && _text.isNotEmpty) {
      final targetChar = (clamped * _text.length).round().clamp(
        0,
        _text.length - 1,
      );
      _hasPlayedToEnd = false;
      progressNotifier.value = clamped;
      currentCharIndexNotifier.value = targetChar;
      if (isPlayingNotifier.value) {
        await _startFallbackStreaming(startCharIndex: targetChar);
      } else {
        await _fallbackTts.seekToCharIndex(targetChar);
      }
    }
  }

  /// Lompat tepat ke posisi [target] dalam detik/milidetik audio asli.
  Future<void> seekToPosition(Duration target) async {
    if (_disposed) return;
    final tl = _timeline;
    if (tl == null || tl.isEmpty || !_isPreparedForCurrentDoc) {
      _pendingStartPosition = target;
      _isDragging = false;
      return;
    }

    final clampedMs = target.inMilliseconds.clamp(
      0,
      totalDurationNotifier.value.inMilliseconds,
    );
    final safeTarget = Duration(milliseconds: clampedMs);
    await _seekInternal(safeTarget);
  }

  /// Lompat relatif sebesar [deltaSeconds] (mis. `-10` atau `+10` detik asli).
  Future<void> seekRelativeSeconds(int deltaSeconds) async {
    if (_disposed || _text.trim().isEmpty) return;

    if (_isPreparedForCurrentDoc && totalDurationNotifier.value > Duration.zero) {
      final totalMs = totalDurationNotifier.value.inMilliseconds;
      final currentMs = positionNotifier.value.inMilliseconds;
      final targetMs = (currentMs + deltaSeconds * 1000).clamp(0, totalMs);
      await seekToPosition(Duration(milliseconds: targetMs));
      return;
    }

    if (_usingFallbackStreaming && _text.isNotEmpty) {
      // Fallback kasar berdasarkan ~12 karakter/detik saat tanpa WAV
      final deltaChars = (deltaSeconds * 12 * _speed).round();
      final targetChar = (currentCharIndexNotifier.value + deltaChars).clamp(
        0,
        _text.length - 1,
      );
      await seekToCharIndex(targetChar);
    }
  }

  /// Lompat ke kata pada [charIndex] (dipanggil saat user mengetuk kata di teks).
  Future<void> seekToCharIndex(int charIndex) async {
    if (_disposed || _text.trim().isEmpty) return;
    final safeChar = charIndex.clamp(0, _text.length);

    final tl = _timeline;
    if (tl != null && !tl.isEmpty && _isPreparedForCurrentDoc) {
      final targetPos = tl.positionForCharIndex(safeChar);
      await _seekInternal(targetPos, explicitCharIndex: safeChar);
      return;
    }

    _pendingStartCharIndex = safeChar;
    currentCharIndexNotifier.value = safeChar;
    if (_text.isNotEmpty) {
      progressNotifier.value = (safeChar / _text.length).clamp(0.0, 1.0);
    }

    if (_usingFallbackStreaming) {
      _hasPlayedToEnd = false;
      if (isPlayingNotifier.value) {
        await _startFallbackStreaming(startCharIndex: safeChar);
      } else {
        await _fallbackTts.seekToCharIndex(safeChar);
      }
    }
  }

  /// Ubah kecepatan pemutaran (`1.0`, `1.25`, `1.5`, `2.0`) secara real-time.
  ///
  /// Gaya Spotify Podcasts: total durasi tetap kanonikal `1.0x`, tidak pernah
  /// re-sintesis, dan thumb seek bar tidak pernah melompat.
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

  Future<void> _seekInternal(
    Duration target, {
    int? explicitCharIndex,
  }) async {
    final tl = _timeline;
    if (tl == null) return;

    _isCommittingSeek = true;
    _hasPlayedToEnd =
        totalDurationNotifier.value > Duration.zero &&
        target >= totalDurationNotifier.value;

    // Update UI segera agar responsif dan tidak melompat balik saat await seek()
    positionNotifier.value = target;
    progressNotifier.value = tl.progressForPosition(target);
    currentCharIndexNotifier.value =
        explicitCharIndex ?? tl.charIndexForPosition(target);
    final lang = tl.languageCodeAtPosition(target);
    if (lang != null && activeLanguageCodeNotifier.value != lang) {
      activeLanguageCodeNotifier.value = lang;
    }

    try {
      await _audioAdapter.seek(target);
    } finally {
      _isDragging = false;
      _isCommittingSeek = false;
    }
  }

  Future<void> _prepareAudio({
    required int sessionId,
    required bool autoPlay,
    int? startCharIndex,
  }) async {
    if (_disposed || sessionId != _sessionId) return;

    final segments = TtsSegmentPlanner.plan(
      text: _text,
      formattedResult: _formattedResult,
      languageMode: _languageMode,
      uiLanguageCode: _uiLanguageCode,
    );
    if (segments.isEmpty) return;

    if (!_synthesizer.isSupported) {
      _enterFallbackStreaming(
        sessionId: sessionId,
        autoPlay: autoPlay,
        startCharIndex: startCharIndex,
      );
      return;
    }

    final cacheKey = TtsAudioCache.computeKey(
      text: _text,
      languageMode: _languageMode,
      uiLanguageCode: _uiLanguageCode,
      voiceGeneration: _voiceGeneration.toString(),
    );

    try {
      SynthesizedAudioResult? synthResult = await _cache.get(cacheKey);
      if (_disposed || sessionId != _sessionId) return;

      if (synthResult == null) {
        final wavPath = await _cache.wavPathForKey(cacheKey);
        if (_disposed || sessionId != _sessionId) return;

        isPreparingNotifier.value = true;
        prepareProgressNotifier.value = 0.0;

        synthResult = await _synthesizer.synthesizeBatch(
          sessionId: sessionId,
          outputPath: wavPath,
          segments: segments,
          onProgress: (completed, total) {
            if (_disposed || sessionId != _sessionId) return;
            if (total > 0) {
              prepareProgressNotifier.value = (completed / total).clamp(
                0.0,
                1.0,
              );
            }
          },
        );

        if (_disposed || sessionId != _sessionId) return;
        if (synthResult == null) {
          // Dibatalkan oleh sesi baru
          isPreparingNotifier.value = false;
          prepareProgressNotifier.value = null;
          return;
        }

        await _cache.put(cacheKey, synthResult);
        if (_disposed || sessionId != _sessionId) return;
      }

      // Laporkan paket suara offline yang hilang (jika ada fallback bahasa)
      if (synthResult.missingVoices.isNotEmpty) {
        for (final entry in synthResult.missingVoices.entries) {
          onMissingVoicePack?.call(entry.key, entry.value);
        }
      }

      final initialPos = _pendingStartPosition;
      final loadedDuration = await _audioAdapter.setFilePath(
        synthResult.filePath,
        initialPosition: initialPos,
      );
      if (_disposed || sessionId != _sessionId) return;

      final exactDuration =
          (loadedDuration != null && loadedDuration > Duration.zero)
          ? loadedDuration
          : synthResult.totalDuration;

      final timeline = AudioWordTimeline.fromSynthesizedSegments(
        text: _text,
        totalDuration: exactDuration,
        segments: synthResult.segments,
      );

      _timeline = timeline;
      _isPreparedForCurrentDoc = true;
      _usingFallbackStreaming = false;
      isPreparingNotifier.value = false;
      prepareProgressNotifier.value = null;
      totalDurationNotifier.value = exactDuration;

      // Terapkan posisi awal jika user sudah mengetuk kata / seek saat persiapan
      Duration startPos = initialPos ?? Duration.zero;
      final pendingChar = startCharIndex ?? _pendingStartCharIndex;
      if (initialPos == null && pendingChar != null && pendingChar > 0) {
        startPos = timeline.positionForCharIndex(pendingChar);
        if (startPos > Duration.zero) {
          await _audioAdapter.seek(startPos);
          if (_disposed || sessionId != _sessionId) return;
        }
      }
      _pendingStartPosition = null;
      _pendingStartCharIndex = null;

      positionNotifier.value = startPos;
      progressNotifier.value = timeline.progressForPosition(startPos);
      currentCharIndexNotifier.value = timeline.charIndexForPosition(startPos);
      final initialLang = timeline.languageCodeAtPosition(startPos);
      if (initialLang != null) {
        activeLanguageCodeNotifier.value = initialLang;
      }

      await _audioAdapter.setSpeed(_speed);
      if (_disposed || sessionId != _sessionId) return;

      if (autoPlay || _playWhenPrepared) {
        _playWhenPrepared = false;
        await _audioAdapter.play();
        if (!_disposed && sessionId == _sessionId) {
          isPlayingNotifier.value = true;
        }
      }
    } on TtsSynthesisUnavailableException catch (e) {
      debugPrint(
        '[DocumentAudioPlayer] Native synthesizer unavailable, fallback to streaming TTS: $e',
      );
      if (_disposed || sessionId != _sessionId) return;
      isPreparingNotifier.value = false;
      prepareProgressNotifier.value = null;
      _enterFallbackStreaming(
        sessionId: sessionId,
        autoPlay: autoPlay || _playWhenPrepared,
        startCharIndex: startCharIndex ?? _pendingStartCharIndex,
      );
    } catch (e) {
      debugPrint('[DocumentAudioPlayer] Audio preparation error: $e');
      if (_disposed || sessionId != _sessionId) return;
      isPreparingNotifier.value = false;
      prepareProgressNotifier.value = null;
      _enterFallbackStreaming(
        sessionId: sessionId,
        autoPlay: autoPlay || _playWhenPrepared,
        startCharIndex: startCharIndex ?? _pendingStartCharIndex,
      );
    }
  }

  void _enterFallbackStreaming({
    required int sessionId,
    required bool autoPlay,
    int? startCharIndex,
  }) {
    if (_disposed || sessionId != _sessionId) return;
    _usingFallbackStreaming = true;
    _isPreparedForCurrentDoc = false;
    _playWhenPrepared = false;
    _attachFallbackListeners();

    if (autoPlay) {
      unawaited(_startFallbackStreaming(startCharIndex: startCharIndex ?? 0));
    }
  }

  void _attachFallbackListeners() {
    _fallbackTts.onActiveLanguageChanged = (langCode) {
      if (_disposed || !_usingFallbackStreaming) return;
      activeLanguageCodeNotifier.value = langCode;
    };
    _fallbackTts.onMissingVoicePack = (missing, fallback) {
      if (_disposed || !_usingFallbackStreaming) return;
      onMissingVoicePack?.call(missing, fallback);
    };
    _fallbackTts.onStart = () {
      if (_disposed || !_usingFallbackStreaming) return;
      isPlayingNotifier.value = true;
    };
    _fallbackTts.onPause = () {
      if (_disposed || !_usingFallbackStreaming) return;
      isPlayingNotifier.value = false;
    };
    _fallbackTts.onProgress = (progress, word, [charIndex]) {
      if (_disposed || !_usingFallbackStreaming || _isDragging) return;
      if (charIndex != null) {
        currentCharIndexNotifier.value = charIndex;
        if (_text.isNotEmpty) {
          progressNotifier.value = (charIndex / _text.length).clamp(0.0, 1.0);
        }
      } else {
        progressNotifier.value = progress.clamp(0.0, 1.0);
      }
    };
    _fallbackTts.onCompletion = () {
      if (_disposed || !_usingFallbackStreaming) return;
      isPlayingNotifier.value = false;
      _hasPlayedToEnd = true;
      progressNotifier.value = _text.isEmpty ? 0.0 : 1.0;
      currentCharIndexNotifier.value = _text.length;
    };
    _fallbackTts.onError = (err) {
      if (_disposed || !_usingFallbackStreaming) return;
      isPlayingNotifier.value = false;
      onError?.call(err);
    };
  }

  Future<void> _startFallbackStreaming({int startCharIndex = 0}) async {
    if (_disposed || _text.trim().isEmpty) return;
    _attachFallbackListeners();
    _hasPlayedToEnd = false;
    _fallbackTts.setUiLanguage(_uiLanguageCode);
    _fallbackTts.setLanguageMode(_languageMode);
    await _fallbackTts.setSpeed(_speed);

    final safeStart = startCharIndex.clamp(0, _text.length);
    if (_formattedResult != null) {
      await _fallbackTts.speakFormattedResult(
        _formattedResult!,
        startCharIndex: safeStart,
      );
    } else {
      await _fallbackTts.speak(_text, startCharIndex: safeStart);
    }
  }

  void _onAudioPosition(Duration pos) {
    if (_disposed ||
        _usingFallbackStreaming ||
        !_isPreparedForCurrentDoc ||
        _isDragging ||
        _isCommittingSeek) {
      return;
    }

    final tl = _timeline;
    if (tl == null || tl.isEmpty) return;

    final total = totalDurationNotifier.value;
    final clampedPos = pos > total ? total : (pos < Duration.zero ? Duration.zero : pos);

    positionNotifier.value = clampedPos;
    progressNotifier.value = tl.progressForPosition(clampedPos);

    // Kompensasi latensi polling + render UI saat sedang memutar agar sorotan
    // kata tidak terasa tertinggal di belakang suara (diskalakan dengan speed).
    final leadMs = isPlayingNotifier.value ? (110 * _speed).round() : 0;
    final rawHighlightPos = clampedPos + Duration(milliseconds: leadMs);
    final highlightPos = rawHighlightPos > total ? total : rawHighlightPos;
    currentCharIndexNotifier.value = tl.charIndexForPosition(highlightPos);

    final lang = tl.languageCodeAtPosition(highlightPos);
    if (lang != null && activeLanguageCodeNotifier.value != lang) {
      activeLanguageCodeNotifier.value = lang;
    }
  }

  void _onAudioState(AudioPlayerPlaybackState state) {
    if (_disposed || _usingFallbackStreaming || !_isPreparedForCurrentDoc) {
      return;
    }

    if (state.completed) {
      _hasPlayedToEnd = true;
      isPlayingNotifier.value = false;
      final end = totalDurationNotifier.value;
      positionNotifier.value = end;
      progressNotifier.value = end > Duration.zero ? 1.0 : 0.0;
      currentCharIndexNotifier.value = _text.length;
      // Pause ExoPlayer di ujung agar panggilan play() berikutnya memulai ulang bersih.
      unawaited(_audioAdapter.pause());
      return;
    }

    isPlayingNotifier.value = state.playing;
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
    switch (mode) {
      case TtsLanguageMode.indonesian:
        return TextLanguageDetector.indonesianCode;
      case TtsLanguageMode.english:
        return TextLanguageDetector.englishCode;
      case TtsLanguageMode.auto:
        return uiLang.toLowerCase().startsWith('en')
            ? TextLanguageDetector.englishCode
            : TextLanguageDetector.indonesianCode;
    }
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
