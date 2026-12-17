import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/text_formatter.dart';
import 'package:eye_lens/services/speech/tts_chunk_runner.dart';
import 'package:eye_lens/services/speech/tts_voice_manager.dart';

part 'tts_playback_controller.dart';

enum TtsState { playing, stopped, paused }

/// Sumber suara yang sedang dibacakan. Suara [alert] tidak boleh mengubah
/// progres dokumen karena teksnya bukan bagian dari teks yang ditampilkan.
enum TtsMode { document, alert }

/// Mode pemilihan bahasa bacaan TTS.
enum TtsLanguageMode {
  /// Deteksi otomatis Bahasa Indonesia / Bahasa Inggris per paragraf.
  auto,

  /// Paksa bacaan menggunakan Bahasa Indonesia (`id-ID`).
  indonesian,

  /// Paksa bacaan menggunakan Bahasa Inggris (`en-US`).
  english,
}

typedef TtsProgressCallback = void Function(
  double progress,
  String currentWord, [
  int? charIndex,
]);

/// Layanan Text-to-Speech streaming berbasis `flutter_tts` untuk suara peringatan
/// (`speakAlert`) serta jalur cadangan [DocumentAudioPlayer].
///
/// Alur Baca Suara (TTS):
/// 1. [SpeechScreen] / [SpeechController] memanggil [DocumentAudioPlayer] atau [TtsService].
/// 2. [TtsVoiceManager] mengelola bahasa, voice offline, dan notifikasi paket suara hilang.
/// 3. [TtsChunkRunner] membagi teks per segmen bahasa dan batas panjang chunk.
/// 4. [TtsService] meneruskan potongan teks ke mesin `FlutterTts` native.
class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;

  final FlutterTts _flutterTts = FlutterTts();
  late final TtsVoiceManager _voiceManager;
  final TtsChunkRunner _chunkRunner = TtsChunkRunner();

  TtsState _state = TtsState.stopped;
  TtsState get state => _state;

  /// Sumber suara saat ini. Suara [TtsMode.alert] sengaja dipisah agar tidak
  /// menggeser progres teks dokumen.
  TtsMode _mode = TtsMode.document;
  TtsMode get mode => _mode;
  bool get isPlaying => _state == TtsState.playing;
  bool get isPaused => _state == TtsState.paused;

  String _fullText = '';
  int _charOffset = 0;
  int _currentCharIndex = 0;
  double _speedMultiplier = 1.0;
  double get speedMultiplier => _speedMultiplier;

  TtsLanguageMode get languageMode => _voiceManager.languageMode;
  String get uiLanguageCode => _voiceManager.uiLanguageCode;
  String get activeEngineLanguage => _voiceManager.currentActiveLanguage;

  late final Future<void> _initFuture;
  int _activeUtteranceSessionId = -1;

  FormattedTextResult? _formattedResult;
  int _currentParagraphIndex = 0;
  int _charOffsetInParagraph = 0;
  Timer? _paragraphPauseTimer;
  int _playbackSessionId = 0;

  TtsProgressCallback? onProgress;
  VoidCallback? onStart;
  VoidCallback? onCompletion;
  VoidCallback? onPause;
  void Function(String error)? onError;

  /// Dipanggil setiap kali bahasa engine yang aktif berubah (`id-ID` / `en-US`).
  void Function(String activeLanguageCode)? onActiveLanguageChanged;

  /// Dipanggil maksimal 1x per bahasa per sesi ketika paket suara offline
  /// tidak ditemukan di perangkat dan sistem melakukan fallback.
  void Function(String missingLanguageCode, String fallbackLanguageCode)?
      onMissingVoicePack;

  TtsService._internal() {
    _voiceManager = TtsVoiceManager(_flutterTts);
    _initFuture = _initTts();
  }

  /// Whether Android reports at least one installed text-to-speech engine.
  Future<bool> get isAvailable async {
    try {
      final engines = await _flutterTts.getEngines;
      return engines is List && engines.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Apakah paket suara [languageCode] (`id-ID` / `en-US`) terdeteksi tersedia.
  bool isLanguageVoiceAvailable(String languageCode) =>
      _voiceManager.isLanguageVoiceAvailable(languageCode);

  /// Memperbarui cache ketersediaan paket suara offline (`id-ID` & `en-US`).
  Future<void> refreshVoiceAvailability({bool resetNotifications = false}) =>
      _voiceManager.refreshVoiceAvailability(resetNotifications: resetNotifications);

  /// Mengatur mode bahasa bacaan (`auto`, `indonesian`, atau `english`).
  void setLanguageMode(TtsLanguageMode mode) => _voiceManager.setLanguageMode(mode);

  /// Mengatur bahasa UI aplikasi (digunakan sebagai fallback teks ambigu dan
  /// bahasa suara peringatan `speakAlert`).
  void setUiLanguage(String languageCode) {
    _voiceManager.setUiLanguage(
      languageCode,
      canResetDetected: _state == TtsState.stopped && _fullText.isEmpty,
    );
  }

  /// Mereset konteks deteksi bahasa dokumen.
  void resetDocumentLanguageContext({bool resetMissingNotifications = false}) =>
      _voiceManager.resetDocumentLanguageContext(
        resetMissingNotifications: resetMissingNotifications,
      );

  Future<void> setLanguage(String languageCode) async {
    await _initFuture;
    final normalized = TtsVoiceManager.normalizeSupportedCode(languageCode);
    _voiceManager.activeEngineLanguage = normalized;
    await _voiceManager.applyNativeLanguageAndRate(
      normalized,
      speedMultiplier: _speedMultiplier,
    );
    onActiveLanguageChanged?.call(_voiceManager.activeEngineLanguage!);
  }

  Future<void> setSpeed(double speedMultiplier) async {
    await _initFuture;
    _speedMultiplier = speedMultiplier;
    final nativeRate = (0.5 * speedMultiplier).clamp(0.1, 1.0);
    await _flutterTts.setSpeechRate(nativeRate);
  }

  /// Membacakan teks terformat berbasis paragraf dengan jeda 300 ms antar paragraf.
  Future<void> speakFormattedResult(
    FormattedTextResult result, {
    int startCharIndex = 0,
  }) async {
    _mode = TtsMode.document;
    _paragraphPauseTimer?.cancel();
    final sessionId = ++_playbackSessionId;

    _formattedResult = result;
    _fullText = result.fullText;

    if (result.paragraphs.isEmpty) {
      await speak(result.fullText);
      return;
    }

    final startPosition = _chunkRunner.findParagraphAt(startCharIndex, result);
    _currentParagraphIndex = startPosition.index;
    _charOffsetInParagraph = startPosition.offset;
    _currentCharIndex = startCharIndex;
    _voiceManager.lastDetectedLanguage = _voiceManager
        .resolveContextLanguageBeforeParagraph(result, _currentParagraphIndex);
    _state = TtsState.playing;

    await _flutterTts.stop();
    if (sessionId != _playbackSessionId || _state != TtsState.playing) return;
    await _speakCurrentParagraph();
  }

  /// Membacakan teks peringatan tanpa menyentuh state dokumen.
  Future<void> speakAlert(String text, {String? languageCode}) async {
    if (text.trim().isEmpty) return;
    final alertSessionId = ++_playbackSessionId;
    await _initFuture;
    if (alertSessionId != _playbackSessionId) return;

    _paragraphPauseTimer?.cancel();
    _activeUtteranceSessionId = -1;
    _mode = TtsMode.alert;
    _state = TtsState.stopped;
    await _flutterTts.stop();
    if (alertSessionId != _playbackSessionId || _mode != TtsMode.alert) return;

    final alertLang = TtsVoiceManager.normalizeSupportedCode(
      languageCode ?? _voiceManager.uiLanguageCode,
    );
    if (alertLang != _voiceManager.activeEngineLanguage) {
      await _voiceManager.applyNativeLanguageAndRate(
        alertLang,
        speedMultiplier: _speedMultiplier,
      );
      if (alertSessionId != _playbackSessionId || _mode != TtsMode.alert) {
        return;
      }
      _voiceManager.activeEngineLanguage = alertLang;
    }

    await _flutterTts.speak(text);
  }

  /// Membacakan teks mentah (fallback / riwayat).
  Future<void> speak(String text, {int startCharIndex = 0}) async {
    if (text.trim().isEmpty) return;

    _mode = TtsMode.document;
    _paragraphPauseTimer?.cancel();
    final sessionId = ++_playbackSessionId;
    _formattedResult = null;

    _fullText = text;
    final safeStart = startCharIndex
        .clamp(0, max(0, text.length - 1))
        .toInt();
    _charOffset = safeStart;
    _currentCharIndex = safeStart;
    _voiceManager.lastDetectedLanguage = _voiceManager
        .resolveContextLanguageForRawPrefix(text, safeStart);
    _state = TtsState.playing;

    final remaining = safeStart > 0 ? text.substring(safeStart) : text;
    _chunkRunner.rawChunks = _chunkRunner.buildChunksForRawText(
      remaining,
      baseOffset: safeStart,
      voiceManager: _voiceManager,
    );
    _chunkRunner.rawChunkIndex = 0;

    await _flutterTts.stop();
    if (sessionId != _playbackSessionId || _state != TtsState.playing) return;
    if (_chunkRunner.rawChunks.isEmpty) {
      _state = TtsState.stopped;
      onCompletion?.call();
      return;
    }
    await _speakChunk(_chunkRunner.rawChunks.first, sessionId: sessionId);
  }

  Future<void> pause() async {
    _paragraphPauseTimer?.cancel();
    if (_state != TtsState.playing) return;
    final res = await _flutterTts.pause();
    if (res == 1) {
      _state = TtsState.paused;
      onPause?.call();
    }
  }

  Future<void> resume() async {
    if (_state != TtsState.paused) return;
    _mode = TtsMode.document;
    final sessionId = ++_playbackSessionId;
    _state = TtsState.playing;
    onStart?.call();

    if (_formattedResult != null) {
      final pos = _chunkRunner.findParagraphAt(
        _currentCharIndex,
        _formattedResult!,
      );
      _currentParagraphIndex = pos.index;
      _charOffsetInParagraph = pos.offset;
      await _speakCurrentParagraph();
      return;
    }

    final safeOffset = _currentCharIndex.clamp(0, _fullText.length);
    _charOffset = safeOffset;
    _voiceManager.lastDetectedLanguage = _voiceManager
        .resolveContextLanguageForRawPrefix(_fullText, safeOffset);
    _chunkRunner.rawChunks = _chunkRunner.buildChunksForRawText(
      _fullText.substring(safeOffset),
      baseOffset: safeOffset,
      voiceManager: _voiceManager,
    );
    _chunkRunner.rawChunkIndex = 0;
    if (_chunkRunner.rawChunks.isEmpty) {
      _state = TtsState.stopped;
      return;
    }
    await _speakChunk(_chunkRunner.rawChunks.first, sessionId: sessionId);
  }

  Future<void> stop() async {
    _paragraphPauseTimer?.cancel();
    _playbackSessionId++;
    _activeUtteranceSessionId = -1;
    _mode = TtsMode.document;
    _state = TtsState.stopped;
    _charOffset = 0;
    _currentCharIndex = 0;
    _currentParagraphIndex = 0;
    _charOffsetInParagraph = 0;
    _fullText = '';
    _formattedResult = null;
    _chunkRunner.resetAll();
    await _flutterTts.stop();
  }

  /// Melompat ke fraksi progres tertentu.
  Future<void> seekTo(double fraction) async {
    if (_fullText.isEmpty) return;
    final targetChar = (fraction.clamp(0.0, 0.98) * _fullText.length).round();
    await seekToCharIndex(targetChar);
  }

  /// Melompat ke indeks karakter tertentu pada teks akhir.
  Future<void> seekToCharIndex(int targetCharIndex) =>
      _seekToCharIndexImpl(targetCharIndex);

  void dispose() {
    _paragraphPauseTimer?.cancel();
    _flutterTts.stop();
  }
}
