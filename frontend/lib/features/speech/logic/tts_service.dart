import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_text_chunker.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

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

class _TtsSpeechChunk {
  final String text;
  final int offsetInParent;
  final String languageCode;

  const _TtsSpeechChunk({
    required this.text,
    required this.offsetInParent,
    required this.languageCode,
  });
}

class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;

  final FlutterTts _flutterTts = FlutterTts();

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

  // Manajemen bahasa (dipisah tegas antara mode dokumen, bahasa UI, dan engine).
  TtsLanguageMode _languageMode = TtsLanguageMode.auto;
  TtsLanguageMode get languageMode => _languageMode;

  String _uiLanguageCode = TextLanguageDetector.indonesianCode;
  String get uiLanguageCode => _uiLanguageCode;

  String? _activeEngineLanguage;
  String get activeEngineLanguage =>
      _activeEngineLanguage ?? _uiLanguageCode;

  String _lastDetectedLanguage = TextLanguageDetector.indonesianCode;
  late final Future<void> _initFuture;
  int _activeUtteranceSessionId = -1;

  // Cache ketersediaan paket suara offline di HP.
  final Map<String, bool> _voiceAvailability = {
    TextLanguageDetector.indonesianCode: true,
    TextLanguageDetector.englishCode: true,
  };
  final Map<String, Map<String, String>> _offlineVoices = {};
  bool _voiceAvailabilityLoaded = false;
  final Set<String> _notifiedMissingLanguages = {};

  // Guard 1x fallback saat engine melempar error di mode offline.
  bool _hasFallbackRetriedCurrentChunk = false;
  String? _lastAttemptedChunkText;
  String? _lastAttemptedChunkLanguage;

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
  bool isLanguageVoiceAvailable(String languageCode) {
    return _voiceAvailability[languageCode] ?? true;
  }

  // Manajemen paragraf
  FormattedTextResult? _formattedResult;
  int _currentParagraphIndex = 0;
  int _charOffsetInParagraph = 0;
  Timer? _paragraphPauseTimer;
  int _playbackSessionId = 0;

  // Potongan teks per permintaan TTS. Sebagian mesin membatasi panjang teks.
  List<_TtsSpeechChunk> _rawChunks = const [];
  int _rawChunkIndex = 0;

  List<_TtsSpeechChunk> _paragraphChunks = const [];
  int _paragraphChunkIndex = 0;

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
    _initFuture = _initTts();
  }

  Future<void> _initTts() async {
    await _flutterTts.setSpeechRate(0.5); // FlutterTts normal rate is ~0.5
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);

    _flutterTts.setStartHandler(() {
      if (_mode == TtsMode.alert) return;
      if (_activeUtteranceSessionId != _playbackSessionId) return;
      _state = TtsState.playing;
      onStart?.call();
    });

    _flutterTts.setCompletionHandler(() async {
      // Suara peringatan tidak boleh memicu alur dokumen (lanjut paragraf,
      // onCompletion, atau reset progres layar). Mode tetap [TtsMode.alert]
      // sampai ada pemutaran dokumen baru yang mengubahnya.
      if (_mode == TtsMode.alert) {
        _state = TtsState.stopped;
        return;
      }
      if (_state != TtsState.playing) return;
      // Abaikan callback completion yang terlambat dari sesi sebelumnya
      // (mis. setelah stop(), seek(), atau speakAlert()).
      if (_activeUtteranceSessionId != _playbackSessionId) return;

      _hasFallbackRetriedCurrentChunk = false;

      if (_formattedResult != null) {
        if (_paragraphChunkIndex + 1 < _paragraphChunks.length) {
          await _speakNextParagraphChunk();
        } else {
          await _handleParagraphCompletion();
        }
      } else if (_rawChunkIndex + 1 < _rawChunks.length) {
        await _speakNextRawChunk();
      } else {
        _state = TtsState.stopped;
        _rawChunks = const [];
        _rawChunkIndex = 0;
        _charOffset = 0;
        _currentCharIndex = 0;
        onProgress?.call(1.0, '', _fullText.length);
        onCompletion?.call();
      }
    });

    _flutterTts.setPauseHandler(() {
      if (_mode == TtsMode.alert) return;
      _state = TtsState.paused;
      onPause?.call();
    });

    _flutterTts.setContinueHandler(() {
      if (_mode == TtsMode.alert) return;
      _state = TtsState.playing;
      onStart?.call();
    });

    _flutterTts.setProgressHandler((
      String text,
      int start,
      int end,
      String word,
    ) {
      if (_mode == TtsMode.alert) return;
      if (_state != TtsState.playing) return;
      if (_activeUtteranceSessionId != _playbackSessionId) return;
      if (_fullText.isEmpty) return;
      if (_lastAttemptedChunkText != null &&
          text.isNotEmpty &&
          text != _lastAttemptedChunkText) {
        return;
      }

      int absoluteIndex;
      if (_formattedResult != null &&
          _currentParagraphIndex < _formattedResult!.paragraphs.length) {
        final currentPara =
            _formattedResult!.paragraphs[_currentParagraphIndex];
        final chunkOffset = _paragraphChunkIndex < _paragraphChunks.length
            ? _paragraphChunks[_paragraphChunkIndex].offsetInParent
            : _charOffsetInParagraph;
        absoluteIndex = (currentPara.startIndex + chunkOffset + start)
            .clamp(0, _fullText.length);
      } else {
        final chunkOffset = _rawChunkIndex < _rawChunks.length
            ? _rawChunks[_rawChunkIndex].offsetInParent
            : _charOffset;
        absoluteIndex = (chunkOffset + start).clamp(0, _fullText.length);
      }

      _currentCharIndex = absoluteIndex;
      final progress = (_fullText.isNotEmpty)
          ? (absoluteIndex / _fullText.length).clamp(0.0, 1.0)
          : 0.0;
      onProgress?.call(progress, word, absoluteIndex);
    });

    _flutterTts.setErrorHandler((dynamic msg) {
      if (_mode == TtsMode.alert) {
        _state = TtsState.stopped;
        return;
      }
      if (_activeUtteranceSessionId != _playbackSessionId) return;

      // Jaring pengaman offline: bila chunk gagal diputar pada bahasa target
      // (mis. voice pack ternyata hanya tersedia online), coba fallback 1x
      // ke bahasa alternatif agar tidak diam dan tidak infinite loop.
      if (_state == TtsState.playing &&
          !_hasFallbackRetriedCurrentChunk &&
          _lastAttemptedChunkText != null &&
          _lastAttemptedChunkLanguage != null) {
        final failedLang = _lastAttemptedChunkLanguage!;
        final fallbackLang = _alternateLanguage(failedLang);
        final chunkText = _lastAttemptedChunkText!;
        final sessionId = _playbackSessionId;

        _hasFallbackRetriedCurrentChunk = true;
        _voiceAvailability[failedLang] = false;
        _notifyMissingVoiceOnce(failedLang, fallbackLang);

        unawaited(
          _retryChunkWithFallback(
            text: chunkText,
            fallbackLanguage: fallbackLang,
            sessionId: sessionId,
          ),
        );
        return;
      }

      _state = TtsState.stopped;
      _paragraphPauseTimer?.cancel();
      _rawChunks = const [];
      _rawChunkIndex = 0;
      _paragraphChunks = const [];
      _paragraphChunkIndex = 0;
      onError?.call(msg.toString());
    });
  }

  Future<void> _retryChunkWithFallback({
    required String text,
    required String fallbackLanguage,
    required int sessionId,
  }) async {
    try {
      final ok = await _applyLanguageToEngine(
        fallbackLanguage,
        sessionId: sessionId,
        allowFallback: false,
      );
      if (!ok) return;
      _lastAttemptedChunkLanguage = _activeEngineLanguage;
      _activeUtteranceSessionId = sessionId;
      await _flutterTts.speak(text);
    } catch (e) {
      if (sessionId != _playbackSessionId) return;
      _state = TtsState.stopped;
      onError?.call(e.toString());
    }
  }

  /// Memperbarui cache ketersediaan paket suara offline (`id-ID` & `en-US`).
  ///
  /// Panggil ulang saat aplikasi kembali dari pengaturan sistem
  /// (`AppLifecycleState.resumed`) agar paket suara yang baru diunduh langsung
  /// terdeteksi tanpa perlu restart aplikasi.
  Future<void> refreshVoiceAvailability({
    bool resetNotifications = false,
  }) async {
    if (resetNotifications) {
      _notifiedMissingLanguages.clear();
    }

    _offlineVoices.clear();
    final Map<String, bool> foundOfflineByVoices = {};
    bool parsedVoicesList = false;

    try {
      final dynamic rawVoices = await _flutterTts.getVoices;
      if (rawVoices is List && rawVoices.isNotEmpty) {
        for (final item in rawVoices) {
          if (item is! Map) continue;
          final rawLocale = item['locale']?.toString() ?? '';
          final normalizedLocale = rawLocale.replaceAll('_', '-').toLowerCase();
          String? targetCode;
          if (normalizedLocale == 'id-id' || normalizedLocale.startsWith('id-')) {
            targetCode = TextLanguageDetector.indonesianCode;
          } else if (normalizedLocale == 'en-us' ||
              normalizedLocale.startsWith('en-')) {
            targetCode = TextLanguageDetector.englishCode;
          }
          if (targetCode == null) continue;

          parsedVoicesList = true;
          final networkRequiredRaw =
              item['network_required']?.toString().toLowerCase() ?? '';
          final isNetworkRequired =
              networkRequiredRaw == 'true' || networkRequiredRaw == '1';

          if (!isNetworkRequired) {
            foundOfflineByVoices[targetCode] = true;
            // Simpan voice offline pertama (prioritaskan locale persis id-ID / en-US).
            final isExactMatch =
                normalizedLocale == targetCode.toLowerCase();
            if (!_offlineVoices.containsKey(targetCode) || isExactMatch) {
              final name = item['name']?.toString();
              if (name != null && name.isNotEmpty && rawLocale.isNotEmpty) {
                _offlineVoices[targetCode] = {
                  'name': name,
                  'locale': rawLocale,
                };
              }
            }
          } else {
            foundOfflineByVoices.putIfAbsent(targetCode, () => false);
          }
        }
      }
    } catch (_) {
      // Abaikan bila platform/mock tidak mendukung getVoices.
    }

    for (final langCode in const [
      TextLanguageDetector.indonesianCode,
      TextLanguageDetector.englishCode,
    ]) {
      if (parsedVoicesList && foundOfflineByVoices.containsKey(langCode)) {
        _voiceAvailability[langCode] = foundOfflineByVoices[langCode]!;
        continue;
      }

      try {
        final dynamic available = await _flutterTts.isLanguageAvailable(
          langCode,
        );
        if (available is bool) {
          _voiceAvailability[langCode] = available;
        } else if (available is num) {
          _voiceAvailability[langCode] = available == 1;
        } else {
          _voiceAvailability[langCode] = true;
        }
      } catch (_) {
        _voiceAvailability[langCode] = true;
      }
    }

    _voiceAvailabilityLoaded = true;
  }

  /// Mengatur mode bahasa bacaan (`auto`, `indonesian`, atau `english`).
  void setLanguageMode(TtsLanguageMode mode) {
    _languageMode = mode;
    if (mode == TtsLanguageMode.indonesian) {
      _lastDetectedLanguage = TextLanguageDetector.indonesianCode;
    } else if (mode == TtsLanguageMode.english) {
      _lastDetectedLanguage = TextLanguageDetector.englishCode;
    }
  }

  /// Mengatur bahasa UI aplikasi (digunakan sebagai fallback teks ambigu dan
  /// bahasa suara peringatan `speakAlert`).
  ///
  /// Tidak menimpa [_lastDetectedLanguage] saat dokumen sedang aktif dibaca
  /// agar paragraf pendek/angka tetap mewarisi bahasa paragraf sebelumnya.
  void setUiLanguage(String languageCode) {
    final normalized = _normalizeSupportedCode(languageCode);
    if (_uiLanguageCode == normalized) return;
    _uiLanguageCode = normalized;
    if (_languageMode == TtsLanguageMode.auto &&
        _state == TtsState.stopped &&
        _fullText.isEmpty) {
      _lastDetectedLanguage = _uiLanguageCode;
    }
  }

  /// Mereset konteks deteksi bahasa dokumen (panggil saat bingkai crop berubah
  /// atau dokumen baru dimuat).
  void resetDocumentLanguageContext({bool resetMissingNotifications = false}) {
    _lastDetectedLanguage = _preferredFallbackLanguage();
    if (resetMissingNotifications) {
      _notifiedMissingLanguages.clear();
    }
  }

  String _preferredFallbackLanguage() {
    switch (_languageMode) {
      case TtsLanguageMode.indonesian:
        return TextLanguageDetector.indonesianCode;
      case TtsLanguageMode.english:
        return TextLanguageDetector.englishCode;
      case TtsLanguageMode.auto:
        return _uiLanguageCode;
    }
  }

  static String _normalizeSupportedCode(String code) {
    return code.toLowerCase().startsWith('en')
        ? TextLanguageDetector.englishCode
        : TextLanguageDetector.indonesianCode;
  }

  static String _alternateLanguage(String code) {
    return code == TextLanguageDetector.englishCode
        ? TextLanguageDetector.indonesianCode
        : TextLanguageDetector.englishCode;
  }

  void _notifyMissingVoiceOnce(
    String missingLanguageCode,
    String fallbackLanguageCode,
  ) {
    if (_notifiedMissingLanguages.add(missingLanguageCode)) {
      onMissingVoicePack?.call(missingLanguageCode, fallbackLanguageCode);
    }
  }

  /// Menangani penyelesaian satu paragraf dan memberikan jeda 300 ms sebelum paragraf berikutnya.
  Future<void> _handleParagraphCompletion() async {
    final result = _formattedResult;
    if (result == null) return;

    final nextIndex = _currentParagraphIndex + 1;
    if (nextIndex < result.paragraphs.length) {
      _currentParagraphIndex = nextIndex;
      _charOffsetInParagraph = 0;
      _paragraphChunks = const [];
      _paragraphChunkIndex = 0;
      final sessionId = ++_playbackSessionId;

      _paragraphPauseTimer?.cancel();
      _paragraphPauseTimer = Timer(
        const Duration(milliseconds: TextFormatterConfig.paragraphPauseMs),
        () async {
          if (sessionId != _playbackSessionId || _state != TtsState.playing) {
            return;
          }
          await _speakCurrentParagraph();
        },
      );
    } else {
      // Seluruh paragraf selesai dibacakan
      _state = TtsState.stopped;
      _charOffset = 0;
      _currentCharIndex = 0;
      _currentParagraphIndex = 0;
      _charOffsetInParagraph = 0;
      onProgress?.call(1.0, '', _fullText.length);
      onCompletion?.call();
    }
  }

  List<_TtsSpeechChunk> _buildChunksForText(
    String text, {
    required int baseOffset,
    required String fallbackLanguage,
  }) {
    if (text.trim().isEmpty) return const [];

    if (_languageMode != TtsLanguageMode.auto) {
      final manualLang = _preferredFallbackLanguage();
      final parts = TtsTextChunker.split(text);
      final chunks = <_TtsSpeechChunk>[];
      var runningOffset = baseOffset;
      for (final part in parts) {
        chunks.add(
          _TtsSpeechChunk(
            text: part,
            offsetInParent: runningOffset,
            languageCode: manualLang,
          ),
        );
        runningOffset += part.length;
      }
      return chunks;
    }

    final segments = TextLanguageDetector.splitIntoLanguageSegments(
      text,
      fallbackLanguageCode: fallbackLanguage,
    );
    final chunks = <_TtsSpeechChunk>[];

    for (final segment in segments) {
      if (segment.text.trim().isEmpty) continue;
      final parts = TtsTextChunker.split(segment.text);
      var runningOffset = baseOffset + segment.startOffset;
      for (final part in parts) {
        chunks.add(
          _TtsSpeechChunk(
            text: part,
            offsetInParent: runningOffset,
            languageCode: segment.languageCode,
          ),
        );
        runningOffset += part.length;
      }
      _lastDetectedLanguage = segment.languageCode;
    }

    return chunks;
  }

  /// Memecah teks mentah (jalur riwayat / tanpa OCR) per baris/paragraf agar
  /// tetap mendukung deteksi bahasa per paragraf secara konsisten, lalu
  /// menggabungkan baris berurutan yang berbahasa sama agar tidak patah-patah.
  List<_TtsSpeechChunk> _buildChunksForRawText(
    String text, {
    required int baseOffset,
  }) {
    if (text.trim().isEmpty) return const [];

    if (_languageMode != TtsLanguageMode.auto) {
      return _buildChunksForText(
        text,
        baseOffset: baseOffset,
        fallbackLanguage: _preferredFallbackLanguage(),
      );
    }

    final mergedRuns = <({String text, int startOffset, String languageCode})>[];
    var start = 0;
    while (start < text.length) {
      final newlineIdx = text.indexOf('\n', start);
      final end = newlineIdx == -1 ? text.length : newlineIdx + 1;
      final line = text.substring(start, end);

      if (line.trim().isEmpty) {
        if (mergedRuns.isNotEmpty) {
          final prev = mergedRuns.removeLast();
          mergedRuns.add((
            text: prev.text + line,
            startOffset: prev.startOffset,
            languageCode: prev.languageCode,
          ));
        }
        start = end;
        continue;
      }

      final segments = TextLanguageDetector.splitIntoLanguageSegments(
        line,
        fallbackLanguageCode: _lastDetectedLanguage,
      );
      for (final segment in segments) {
        final segStart = baseOffset + start + segment.startOffset;
        if (mergedRuns.isNotEmpty &&
            mergedRuns.last.languageCode == segment.languageCode &&
            mergedRuns.last.startOffset + mergedRuns.last.text.length ==
                segStart) {
          final prev = mergedRuns.removeLast();
          mergedRuns.add((
            text: prev.text + segment.text,
            startOffset: prev.startOffset,
            languageCode: prev.languageCode,
          ));
        } else {
          mergedRuns.add((
            text: segment.text,
            startOffset: segStart,
            languageCode: segment.languageCode,
          ));
        }
        _lastDetectedLanguage = segment.languageCode;
      }
      start = end;
    }

    final chunks = <_TtsSpeechChunk>[];
    for (final run in mergedRuns) {
      if (run.text.trim().isEmpty) continue;
      final parts = TtsTextChunker.split(run.text);
      var runningOffset = run.startOffset;
      for (final part in parts) {
        chunks.add(
          _TtsSpeechChunk(
            text: part,
            offsetInParent: runningOffset,
            languageCode: run.languageCode,
          ),
        );
        runningOffset += part.length;
      }
    }

    return chunks;
  }

  /// Menentukan konteks bahasa paragraf sebelum [paragraphIndex] agar seek
  /// langsung ke paragraf pendek/angka tetap mewarisi konteks yang benar.
  String _resolveContextLanguageBeforeParagraph(
    FormattedTextResult result,
    int paragraphIndex,
  ) {
    if (_languageMode != TtsLanguageMode.auto) {
      return _preferredFallbackLanguage();
    }
    var contextLang =
        TextLanguageDetector.detect(result.fullText).languageCode ??
        _uiLanguageCode;
    final limit = paragraphIndex.clamp(0, result.paragraphs.length);
    for (var i = 0; i < limit; i++) {
      final detected = TextLanguageDetector.detect(result.paragraphs[i].text);
      if (detected.languageCode != null) {
        contextLang = detected.languageCode!;
      }
    }
    return contextLang;
  }

  Future<bool> _applyLanguageToEngine(
    String desiredLanguageCode, {
    required int sessionId,
    bool allowFallback = true,
  }) async {
    await _initFuture;
    if (sessionId != _playbackSessionId || _state != TtsState.playing) {
      return false;
    }

    if (!_voiceAvailabilityLoaded) {
      await refreshVoiceAvailability();
      if (sessionId != _playbackSessionId || _state != TtsState.playing) {
        return false;
      }
    }

    var resolvedLanguage = _normalizeSupportedCode(desiredLanguageCode);
    if (allowFallback && !isLanguageVoiceAvailable(resolvedLanguage)) {
      final fallback = _alternateLanguage(resolvedLanguage);
      _notifyMissingVoiceOnce(resolvedLanguage, fallback);
      if (isLanguageVoiceAvailable(fallback)) {
        resolvedLanguage = fallback;
      }
    }

    if (resolvedLanguage != _activeEngineLanguage) {
      // Panggil setLanguage dulu, lalu setVoice (offline) setelahnya agar
      // setLanguage tidak me-reset voice kembali ke online/default voice.
      await _flutterTts.setLanguage(resolvedLanguage);
      final offlineVoice = _offlineVoices[resolvedLanguage];
      if (offlineVoice != null) {
        try {
          await _flutterTts.setVoice(offlineVoice);
        } catch (_) {
          // Lanjut dengan setLanguage standar bila setVoice tidak didukung.
        }
      }
      // Sebagian mesin TTS Android me-reset speechRate saat setLanguage dipanggil.
      final nativeRate = (0.5 * _speedMultiplier).clamp(0.1, 1.0);
      await _flutterTts.setSpeechRate(nativeRate);

      if (sessionId != _playbackSessionId || _state != TtsState.playing) {
        return false;
      }
      _activeEngineLanguage = resolvedLanguage;
    }

    onActiveLanguageChanged?.call(_activeEngineLanguage!);
    return true;
  }

  Future<void> _speakChunk(
    _TtsSpeechChunk chunk, {
    required int sessionId,
  }) async {
    _hasFallbackRetriedCurrentChunk = false;
    final ok = await _applyLanguageToEngine(
      chunk.languageCode,
      sessionId: sessionId,
    );
    if (!ok) return;

    _lastAttemptedChunkText = chunk.text;
    _lastAttemptedChunkLanguage = _activeEngineLanguage;
    _activeUtteranceSessionId = sessionId;
    await _flutterTts.speak(chunk.text);
  }

  Future<void> _speakCurrentParagraph() async {
    final result = _formattedResult;
    if (result == null || _currentParagraphIndex >= result.paragraphs.length) {
      return;
    }

    final sessionId = _playbackSessionId;
    final para = result.paragraphs[_currentParagraphIndex];
    String textToSpeak = para.text;
    if (_charOffsetInParagraph > 0 &&
        _charOffsetInParagraph < textToSpeak.length) {
      textToSpeak = textToSpeak.substring(_charOffsetInParagraph);
    }

    if (textToSpeak.trim().isEmpty) {
      // Lewati paragraf kosong
      await _handleParagraphCompletion();
      return;
    }

    _paragraphChunks = _buildChunksForText(
      textToSpeak,
      baseOffset: _charOffsetInParagraph,
      fallbackLanguage: _lastDetectedLanguage,
    );
    if (_paragraphChunks.isEmpty) {
      await _handleParagraphCompletion();
      return;
    }
    _paragraphChunkIndex = 0;
    await _speakChunk(_paragraphChunks.first, sessionId: sessionId);
  }

  Future<void> _speakNextParagraphChunk() async {
    final sessionId = _playbackSessionId;
    _paragraphChunkIndex++;
    if (_paragraphChunkIndex >= _paragraphChunks.length) return;
    await _speakChunk(
      _paragraphChunks[_paragraphChunkIndex],
      sessionId: sessionId,
    );
  }

  Future<void> setLanguage(String languageCode) async {
    await _initFuture;
    final normalized = _normalizeSupportedCode(languageCode);
    _activeEngineLanguage = normalized;
    await _flutterTts.setLanguage(normalized);
    final offlineVoice = _offlineVoices[normalized];
    if (offlineVoice != null) {
      try {
        await _flutterTts.setVoice(offlineVoice);
      } catch (_) {}
    }
    final nativeRate = (0.5 * _speedMultiplier).clamp(0.1, 1.0);
    await _flutterTts.setSpeechRate(nativeRate);
    onActiveLanguageChanged?.call(_activeEngineLanguage!);
  }

  Future<void> setSpeed(double speedMultiplier) async {
    await _initFuture;
    _speedMultiplier = speedMultiplier;
    final nativeRate = (0.5 * speedMultiplier).clamp(0.1, 1.0);
    await _flutterTts.setSpeechRate(nativeRate);
  }

  ({int index, int offset}) _findParagraphAt(
    int charIndex,
    FormattedTextResult result,
  ) {
    for (int i = 0; i < result.paragraphs.length; i++) {
      final p = result.paragraphs[i];
      if (charIndex >= p.startIndex && charIndex <= p.endIndex) {
        return (index: i, offset: charIndex - p.startIndex);
      }
    }
    return (index: 0, offset: 0);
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

    // Tentukan paragraf awal berdasarkan startCharIndex
    final startPosition = _findParagraphAt(startCharIndex, result);
    _currentParagraphIndex = startPosition.index;
    _charOffsetInParagraph = startPosition.offset;
    _currentCharIndex = startCharIndex;
    _lastDetectedLanguage = _resolveContextLanguageBeforeParagraph(
      result,
      _currentParagraphIndex,
    );
    _state = TtsState.playing;

    await _flutterTts.stop();
    if (sessionId != _playbackSessionId || _state != TtsState.playing) return;
    await _speakCurrentParagraph();
  }

  /// Membacakan teks peringatan tanpa menyentuh state dokumen.
  ///
  /// Dipakai untuk pengumuman seperti "Teks tidak ditemukan" yang bukan
  /// bagian dari teks yang ditampilkan, sehingga seek bar dokumen tetap diam.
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

    final alertLang = _normalizeSupportedCode(languageCode ?? _uiLanguageCode);
    if (alertLang != _activeEngineLanguage) {
      await _flutterTts.setLanguage(alertLang);
      final offlineVoice = _offlineVoices[alertLang];
      if (offlineVoice != null) {
        try {
          await _flutterTts.setVoice(offlineVoice);
        } catch (_) {}
      }
      final nativeRate = (0.5 * _speedMultiplier).clamp(0.1, 1.0);
      await _flutterTts.setSpeechRate(nativeRate);
      if (alertSessionId != _playbackSessionId || _mode != TtsMode.alert) {
        return;
      }
      _activeEngineLanguage = alertLang;
    }

    // Callback selesai dari dokumen yang baru dihentikan sudah lewat; mode
    // alert sudah aktif sebelum stop dipanggil.
    await _flutterTts.speak(text);
  }

  String _resolveContextLanguageForRawPrefix(String text, int startIndex) {
    if (_languageMode != TtsLanguageMode.auto) {
      return _preferredFallbackLanguage();
    }
    var contextLang =
        TextLanguageDetector.detect(text).languageCode ?? _uiLanguageCode;
    if (startIndex <= 0) return contextLang;
    final prefix = text.substring(0, startIndex.clamp(0, text.length));
    for (final line in prefix.split('\n')) {
      final detected = TextLanguageDetector.detect(line);
      if (detected.languageCode != null) {
        contextLang = detected.languageCode!;
      }
    }
    return contextLang;
  }

  /// Membacakan teks mentah (fallback / riwayat).
  Future<void> speak(String text, {int startCharIndex = 0}) async {
    if (text.trim().isEmpty) return;

    _mode = TtsMode.document;
    _paragraphPauseTimer?.cancel();
    final sessionId = ++_playbackSessionId;
    _formattedResult = null;

    _fullText = text;
    final int safeStart = startCharIndex
        .clamp(0, max(0, text.length - 1))
        .toInt();
    _charOffset = safeStart;
    _currentCharIndex = safeStart;
    _lastDetectedLanguage = _resolveContextLanguageForRawPrefix(
      text,
      safeStart,
    );
    _state = TtsState.playing;
    final remaining = safeStart > 0 ? text.substring(safeStart) : text;
    _rawChunks = _buildChunksForRawText(remaining, baseOffset: safeStart);
    _rawChunkIndex = 0;
    await _flutterTts.stop();
    if (sessionId != _playbackSessionId || _state != TtsState.playing) return;
    if (_rawChunks.isEmpty) {
      _state = TtsState.stopped;
      onCompletion?.call();
      return;
    }
    await _speakChunk(_rawChunks.first, sessionId: sessionId);
  }

  Future<void> _speakNextRawChunk() async {
    final sessionId = _playbackSessionId;
    _rawChunkIndex++;
    if (_rawChunkIndex >= _rawChunks.length) return;
    await _speakChunk(_rawChunks[_rawChunkIndex], sessionId: sessionId);
  }

  Future<void> pause() async {
    _paragraphPauseTimer?.cancel();
    if (_state == TtsState.playing) {
      final res = await _flutterTts.pause();
      if (res == 1) {
        _state = TtsState.paused;
        onPause?.call();
      }
    }
  }

  Future<void> resume() async {
    if (_state == TtsState.paused) {
      _mode = TtsMode.document;
      final sessionId = ++_playbackSessionId;
      _state = TtsState.playing;
      onStart?.call();

      if (_formattedResult != null) {
        final pos = _findParagraphAt(_currentCharIndex, _formattedResult!);
        _currentParagraphIndex = pos.index;
        _charOffsetInParagraph = pos.offset;
        await _speakCurrentParagraph();
      } else {
        final safeOffset = _currentCharIndex.clamp(0, _fullText.length);
        _charOffset = safeOffset;
        final remaining = _fullText.substring(safeOffset);
        _lastDetectedLanguage = _resolveContextLanguageForRawPrefix(
          _fullText,
          safeOffset,
        );
        _rawChunks = _buildChunksForRawText(remaining, baseOffset: safeOffset);
        _rawChunkIndex = 0;
        if (_rawChunks.isEmpty) {
          _state = TtsState.stopped;
          return;
        }
        await _speakChunk(_rawChunks.first, sessionId: sessionId);
      }
    }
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
    _rawChunks = const [];
    _rawChunkIndex = 0;
    _paragraphChunks = const [];
    _paragraphChunkIndex = 0;
    _hasFallbackRetriedCurrentChunk = false;
    _lastAttemptedChunkText = null;
    _lastAttemptedChunkLanguage = null;
    await _flutterTts.stop();
  }

  /// Melompat ke fraksi progres tertentu.
  Future<void> seekTo(double fraction) async {
    if (_fullText.isEmpty) return;
    final targetChar = (fraction.clamp(0.0, 0.98) * _fullText.length).round();
    await seekToCharIndex(targetChar);
  }

  /// Melompat ke indeks karakter tertentu pada teks akhir.
  Future<void> seekToCharIndex(int targetCharIndex) async {
    if (_fullText.isEmpty) return;

    final int maxLen = max(0, _fullText.length - 1);
    final int targetChar = targetCharIndex.clamp(0, maxLen).toInt();
    _currentCharIndex = targetChar;
    final progress = targetChar / _fullText.length;

    if (_formattedResult != null) {
      final result = _formattedResult!;
      final position = _findParagraphAt(targetChar, result);
      _currentParagraphIndex = position.index;
      _charOffsetInParagraph = position.offset;
      _lastDetectedLanguage = _resolveContextLanguageBeforeParagraph(
        result,
        _currentParagraphIndex,
      );

      onProgress?.call(progress, '', targetChar);

      if (_state == TtsState.playing) {
        _paragraphPauseTimer?.cancel();
        final sessionId = ++_playbackSessionId;
        await _flutterTts.stop();
        if (sessionId != _playbackSessionId) return;
        _state = TtsState.playing;
        await _speakCurrentParagraph();
      }
    } else {
      _charOffset = targetChar;
      if (_charOffset > 0 && _charOffset < _fullText.length) {
        final spaceIndex = _fullText.indexOf(' ', _charOffset);
        if (spaceIndex != -1 && spaceIndex - _charOffset < 15) {
          _charOffset = spaceIndex + 1;
        }
      }

      final remainingText = _fullText.substring(_charOffset);
      onProgress?.call(progress, '', _charOffset);

      if (_state == TtsState.playing) {
        final sessionId = ++_playbackSessionId;
        await _flutterTts.stop();
        if (sessionId != _playbackSessionId) return;
        _state = TtsState.playing;
        _lastDetectedLanguage = _resolveContextLanguageForRawPrefix(
          _fullText,
          _charOffset,
        );
        _rawChunks = _buildChunksForRawText(
          remainingText,
          baseOffset: _charOffset,
        );
        _rawChunkIndex = 0;
        if (_rawChunks.isNotEmpty) {
          await _speakChunk(_rawChunks.first, sessionId: sessionId);
        }
      }
    }
  }

  void dispose() {
    _paragraphPauseTimer?.cancel();
    _flutterTts.stop();
  }
}
