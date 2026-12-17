part of 'document_audio_player.dart';

/// Bagian antrean sintesis WAV, cache LRU, dan jalur fallback streaming untuk
/// [DocumentAudioPlayer].
extension _DocumentAudioSynthesizerQueue on DocumentAudioPlayer {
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
      final synthResult = await _getOrSynthesizeAudio(
        cacheKey: cacheKey,
        sessionId: sessionId,
        segments: segments,
      );
      if (_disposed || sessionId != _sessionId) return;
      if (synthResult == null) {
        isPreparingNotifier.value = false;
        prepareProgressNotifier.value = null;
        _status = AudioPlaybackStatus.idle;
        return;
      }

      await _applySynthesizedAudio(
        synthResult: synthResult,
        sessionId: sessionId,
        autoPlay: autoPlay,
        startCharIndex: startCharIndex,
      );
    } on TtsSynthesisUnavailableException catch (e) {
      debugPrint(
        '[DocumentAudioPlayer] Native synthesizer unavailable, fallback to streaming TTS: $e',
      );
      _handlePrepareFallback(
        sessionId: sessionId,
        autoPlay: autoPlay,
        startCharIndex: startCharIndex,
      );
    } catch (e) {
      debugPrint('[DocumentAudioPlayer] Audio preparation error: $e');
      _handlePrepareFallback(
        sessionId: sessionId,
        autoPlay: autoPlay,
        startCharIndex: startCharIndex,
      );
    }
  }

  Future<SynthesizedAudioResult?> _getOrSynthesizeAudio({
    required String cacheKey,
    required int sessionId,
    required List<PlannedTtsSegment> segments,
  }) async {
    final cached = await _cache.get(cacheKey);
    if (_disposed || sessionId != _sessionId) return null;
    if (cached != null) return cached;

    final wavPath = await _cache.wavPathForKey(cacheKey);
    if (_disposed || sessionId != _sessionId) return null;

    _status = AudioPlaybackStatus.preparing;
    isPreparingNotifier.value = true;
    prepareProgressNotifier.value = 0.0;

    final synthResult = await _synthesizer.synthesizeBatch(
      sessionId: sessionId,
      outputPath: wavPath,
      segments: segments,
      onProgress: (completed, total) {
        if (_disposed || sessionId != _sessionId || total <= 0) return;
        prepareProgressNotifier.value = (completed / total).clamp(0.0, 1.0);
      },
    );

    if (_disposed || sessionId != _sessionId || synthResult == null) {
      return null;
    }

    await _cache.put(cacheKey, synthResult);
    return synthResult;
  }

  Future<void> _applySynthesizedAudio({
    required SynthesizedAudioResult synthResult,
    required int sessionId,
    required bool autoPlay,
    int? startCharIndex,
  }) async {
    for (final entry in synthResult.missingVoices.entries) {
      onMissingVoicePack?.call(entry.key, entry.value);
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
    _status = AudioPlaybackStatus.paused;
    isPreparingNotifier.value = false;
    prepareProgressNotifier.value = null;
    totalDurationNotifier.value = exactDuration;

    var startPos = initialPos ?? Duration.zero;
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
        _status = AudioPlaybackStatus.playing;
        isPlayingNotifier.value = true;
      }
    }
  }

  void _handlePrepareFallback({
    required int sessionId,
    required bool autoPlay,
    int? startCharIndex,
  }) {
    if (_disposed || sessionId != _sessionId) return;
    isPreparingNotifier.value = false;
    prepareProgressNotifier.value = null;
    _enterFallbackStreaming(
      sessionId: sessionId,
      autoPlay: autoPlay || _playWhenPrepared,
      startCharIndex: startCharIndex ?? _pendingStartCharIndex,
    );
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
    _status = AudioPlaybackStatus.fallbackStreaming;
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
      _status = AudioPlaybackStatus.fallbackStreaming;
      isPlayingNotifier.value = true;
    };
    _fallbackTts.onPause = () {
      if (_disposed || !_usingFallbackStreaming) return;
      _status = AudioPlaybackStatus.paused;
      isPlayingNotifier.value = false;
    };
    _fallbackTts.onProgress = (progress, word, [charIndex]) {
      if (_disposed || !_usingFallbackStreaming || _isDragging) return;
      if (charIndex != null) {
        currentCharIndexNotifier.value = charIndex;
        if (_text.isNotEmpty) {
          progressNotifier.value = (charIndex / _text.length).clamp(0.0, 1.0);
        }
        return;
      }
      progressNotifier.value = progress.clamp(0.0, 1.0);
    };
    _fallbackTts.onCompletion = () {
      if (_disposed || !_usingFallbackStreaming) return;
      _status = AudioPlaybackStatus.completed;
      isPlayingNotifier.value = false;
      _hasPlayedToEnd = true;
      progressNotifier.value = _text.isEmpty ? 0.0 : 1.0;
      currentCharIndexNotifier.value = _text.length;
    };
    _fallbackTts.onError = (err) {
      if (_disposed || !_usingFallbackStreaming) return;
      _status = AudioPlaybackStatus.error;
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
      return;
    }
    await _fallbackTts.speak(_text, startCharIndex: safeStart);
  }
}
